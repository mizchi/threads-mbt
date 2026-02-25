#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const http = require("node:http");
const os = require("node:os");
const path = require("node:path");

const { chromium } = require("playwright");
const playwrightVersion = require("playwright/package.json").version;

const scenarioOrder = [
  "spawn_join_overhead",
  "parallel_counter",
  "mutex_contention",
  "entry_dispatch_cost",
];

function mustEnv(name) {
  const value = process.env[name];
  if (value === undefined || value.length === 0) {
    throw new Error(`missing required environment variable: ${name}`);
  }
  return value;
}

function toNumber(value) {
  if (typeof value === "number") {
    return value;
  }
  if (typeof value === "string") {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) {
      return parsed;
    }
  }
  throw new Error(`expected numeric value, got: ${value}`);
}

function percentile(sortedSamples, p) {
  if (sortedSamples.length === 0) {
    return 0;
  }
  const index = Math.min(
    sortedSamples.length - 1,
    Math.max(0, Math.ceil(sortedSamples.length * p) - 1),
  );
  return sortedSamples[index];
}

function summary(samplesMs) {
  const sorted = [...samplesMs].sort((a, b) => a - b);
  const total = samplesMs.reduce((sum, x) => sum + x, 0);
  return {
    runs: samplesMs.length,
    mean_ms: total / samplesMs.length,
    median_ms:
      sorted.length % 2 === 1
        ? sorted[(sorted.length - 1) / 2]
        : (sorted[sorted.length / 2 - 1] + sorted[sorted.length / 2]) / 2,
    p95_ms: percentile(sorted, 0.95),
    min_ms: sorted[0],
    max_ms: sorted[sorted.length - 1],
  };
}

function checksumSummary(samples) {
  const sorted = [...samples].sort((a, b) => a - b);
  return {
    min: sorted[0],
    max: sorted[sorted.length - 1],
    median:
      sorted.length % 2 === 1
        ? sorted[(sorted.length - 1) / 2]
        : (sorted[sorted.length / 2 - 1] + sorted[sorted.length / 2]) / 2,
  };
}

function aggregateMoonReports(lines, backendName, runtimeName) {
  const grouped = new Map();
  for (const line of lines) {
    if (!line || !Array.isArray(line.scenarios)) {
      continue;
    }
    for (const scenario of line.scenarios) {
      const name = scenario.scenario;
      if (!grouped.has(name)) {
        grouped.set(name, { samples_ms: [], checksum_samples: [] });
      }
      const bucket = grouped.get(name);
      bucket.samples_ms.push(toNumber(scenario.elapsed_ms));
      bucket.checksum_samples.push(toNumber(scenario.checksum));
    }
  }

  const scenarios = scenarioOrder
    .filter((name) => grouped.has(name))
    .map((name) => {
      const bucket = grouped.get(name);
      return {
        scenario: name,
        samples_ms: bucket.samples_ms,
        checksum_samples: bucket.checksum_samples,
        summary: summary(bucket.samples_ms),
        checksum_summary: checksumSummary(bucket.checksum_samples),
      };
    });

  return {
    backend: backendName,
    runtime: runtimeName,
    scenarios,
  };
}

function parseBenchReportFromConsole(text) {
  if (typeof text !== "string") {
    return null;
  }
  const trimmed = text.trim();
  if (trimmed.length === 0 || trimmed[0] !== "{") {
    return null;
  }
  try {
    const parsed = JSON.parse(trimmed);
    if (
      parsed &&
      typeof parsed === "object" &&
      parsed.backend === "web_worker" &&
      Array.isArray(parsed.scenarios)
    ) {
      return parsed;
    }
  } catch (_err) {
  }
  return null;
}

function contentTypeFor(filePath) {
  const ext = path.extname(filePath);
  if (ext === ".html") {
    return "text/html; charset=utf-8";
  }
  if (ext === ".js") {
    return "application/javascript; charset=utf-8";
  }
  if (ext === ".map") {
    return "application/json; charset=utf-8";
  }
  if (ext === ".css") {
    return "text/css; charset=utf-8";
  }
  return "application/octet-stream";
}

function startStaticServer(rootDir) {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const requestUrl = new URL(req.url || "/", "http://127.0.0.1");
      const route = requestUrl.pathname === "/" ? "/index.html" : requestUrl.pathname;
      const decoded = decodeURIComponent(route);
      const relativePath = decoded.replace(/^\/+/, "");
      const absolutePath = path.resolve(rootDir, relativePath);
      const rootWithSep = rootDir.endsWith(path.sep)
        ? rootDir
        : `${rootDir}${path.sep}`;
      if (
        absolutePath !== rootDir &&
        !absolutePath.startsWith(rootWithSep)
      ) {
        res.statusCode = 403;
        res.end("forbidden");
        return;
      }

      let data;
      try {
        data = fs.readFileSync(absolutePath);
      } catch (_err) {
        res.statusCode = 404;
        res.end("not found");
        return;
      }

      res.statusCode = 200;
      res.setHeader("Content-Type", contentTypeFor(absolutePath));
      res.setHeader("Cache-Control", "no-store");
      res.setHeader("Cross-Origin-Opener-Policy", "same-origin");
      res.setHeader("Cross-Origin-Embedder-Policy", "require-corp");
      res.setHeader("Cross-Origin-Resource-Policy", "same-origin");
      res.end(data);
    });

    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      if (!address || typeof address === "string") {
        reject(new Error("failed to resolve server address"));
        return;
      }
      resolve({
        server,
        origin: `http://127.0.0.1:${address.port}`,
      });
    });
  });
}

async function collectOneRun(browser, origin, runIndex, timeoutMs) {
  const context = await browser.newContext();
  const page = await context.newPage();

  let userAgent = "unknown";
  try {
    userAgent = await page.evaluate(() => navigator.userAgent);
  } catch (_err) {
  }

  const report = await new Promise(async (resolve, reject) => {
    let settled = false;
    const timer = setTimeout(() => {
      if (!settled) {
        settled = true;
        reject(new Error(`timed out waiting for browser benchmark report (${timeoutMs} ms)`));
      }
    }, timeoutMs);

    const cleanup = () => {
      clearTimeout(timer);
      page.removeAllListeners("console");
      page.removeAllListeners("pageerror");
    };

    page.on("console", (message) => {
      if (settled) {
        return;
      }
      const parsed = parseBenchReportFromConsole(message.text());
      if (parsed !== null) {
        settled = true;
        cleanup();
        resolve(parsed);
      }
    });

    page.on("pageerror", (err) => {
      if (settled) {
        return;
      }
      settled = true;
      cleanup();
      reject(err);
    });

    try {
      await page.goto(
        `${origin}/index.html?run=${runIndex}&ts=${Date.now()}`,
        { waitUntil: "load" },
      );
    } catch (err) {
      if (!settled) {
        settled = true;
        cleanup();
        reject(err);
      }
    }
  });

  await context.close();
  return { report, userAgent };
}

async function main() {
  const rootDir = path.resolve(mustEnv("BENCH_BROWSER_ROOT"));
  const outPath = path.resolve(mustEnv("BENCH_OUT_PATH"));
  const runs = Number(mustEnv("BENCH_RUNS"));
  const timeoutMs = Number(process.env.BENCH_BROWSER_TIMEOUT_MS ?? 120_000);
  const headless = (process.env.BENCH_BROWSER_HEADLESS ?? "true") !== "false";

  if (!Number.isFinite(runs) || runs < 3) {
    throw new Error(`BENCH_RUNS must be >= 3: ${runs}`);
  }
  if (!Number.isFinite(timeoutMs) || timeoutMs <= 0) {
    throw new Error(`BENCH_BROWSER_TIMEOUT_MS must be > 0: ${timeoutMs}`);
  }

  if (!fs.existsSync(path.join(rootDir, "index.html"))) {
    throw new Error(`missing browser bench page: ${path.join(rootDir, "index.html")}`);
  }

  const { server, origin } = await startStaticServer(rootDir);
  let browser;
  try {
    browser = await chromium.launch({ headless });
  } catch (err) {
    throw new Error(
      `failed to launch Playwright Chromium. Try: npx --yes --package=playwright playwright install chromium\n${String(err)}`,
    );
  }

  const reports = [];
  let userAgent = "unknown";
  let browserVersion = "unknown";
  try {
    browserVersion = browser.version();
    for (let i = 0; i < runs; i++) {
      const run = await collectOneRun(browser, origin, i, timeoutMs);
      reports.push(run.report);
      if (userAgent === "unknown" && run.userAgent.length > 0) {
        userAgent = run.userAgent;
      }
    }
  } finally {
    if (browser) {
      await browser.close();
    }
    await new Promise((resolve) => server.close(resolve));
  }

  if (reports.length !== runs) {
    throw new Error(`web_worker run count mismatch: expected ${runs}, got ${reports.length}`);
  }

  const aggregate = aggregateMoonReports(
    reports,
    "web_worker",
    "playwright chromium",
  );

  for (const scenarioName of scenarioOrder) {
    const scenario = aggregate.scenarios.find((x) => x.scenario === scenarioName);
    if (!scenario) {
      throw new Error(`missing scenario in web_worker benchmark: ${scenarioName}`);
    }
    if (scenario.samples_ms.length !== runs) {
      throw new Error(
        `web_worker run count mismatch for ${scenarioName}: expected ${runs}, got ${scenario.samples_ms.length}`,
      );
    }
  }

  const out = {
    schema_version: 1,
    generated_at: new Date().toISOString(),
    config: {
      threads: Number(mustEnv("BENCH_THREADS")),
      warmup: Number(mustEnv("BENCH_WARMUP")),
      runs,
      loops_per_thread: Number(mustEnv("BENCH_LOOPS")),
      inner_iterations: Number(mustEnv("BENCH_INNER_ITERATIONS")),
    },
    environment: {
      os: process.env.BENCH_OS ?? os.platform(),
      arch: process.env.BENCH_ARCH ?? os.arch(),
      hostname: process.env.BENCH_HOST ?? os.hostname(),
      cpu_model:
        process.env.BENCH_CPU_MODEL ??
        ((os.cpus()[0] && os.cpus()[0].model) || "unknown"),
      versions: {
        node: process.env.BENCH_NODE_VERSION ?? process.version,
        moon: process.env.BENCH_MOON_VERSION ?? "unknown",
        playwright: playwrightVersion,
        chromium: browserVersion,
      },
      browser: {
        engine: "chromium",
        user_agent: userAgent,
      },
    },
    backends: [aggregate],
  };

  fs.writeFileSync(outPath, `${JSON.stringify(out, null, 2)}\n`);
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : String(err));
  process.exit(1);
});
