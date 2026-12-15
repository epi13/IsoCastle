import { defineConfig, devices } from "@playwright/test";

const baseURL = process.env.ISOCASTLE_BASE_URL || "http://127.0.0.1:8073/IsoCastle/";

export default defineConfig({
  testDir: "./tests/browser",
  timeout: 120_000,
  expect: { timeout: 20_000 },
  fullyParallel: false,
  workers: 1,
  reporter: [["line"]],
  outputDir: "artifacts/browser/test-results",
  use: {
    baseURL,
    viewport: { width: 1280, height: 720 },
    screenshot: "only-on-failure",
    trace: "retain-on-failure",
    video: "off",
  },
  webServer: process.env.ISOCASTLE_BASE_URL ? undefined : {
    command: "python3 tools/build/web_server.py --root builds/web --port 8073 --base-path /IsoCastle/",
    url: baseURL,
    reuseExistingServer: false,
    timeout: 30_000,
  },
  projects: [
    { name: "chromium", use: { ...devices["Desktop Chrome"], viewport: { width: 1280, height: 720 } } },
    { name: "firefox", use: { ...devices["Desktop Firefox"], viewport: { width: 1280, height: 720 } } },
  ],
});
