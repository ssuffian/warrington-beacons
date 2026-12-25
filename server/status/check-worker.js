const runtime = "https://cdn.jsdelivr.net/pyodide/v0.29.4/full/";

async function download(url) {
  const response = await fetch(url, { cache: "no-store", signal: AbortSignal.timeout(15000) });
  if (!response.ok) throw new Error("Could not load " + new URL(url, location.href).pathname);
  return new Uint8Array(await response.arrayBuffer());
}

self.onmessage = async ({ data: { tabs, huntTabs } }) => {
  try {
    importScripts(runtime + "pyodide.js");
    const python = await loadPyodide({ indexURL: runtime });
    // A failed hunt download only affects the hunt result.
    const hunts = Promise.all(Object.entries(huntTabs).map(async ([tab, url]) =>
      [tab, await download(url).catch(() => null)]));
    const [bundle, ...sheets] = await Promise.all([
      download("validator.zip"),
      ...Object.values(tabs).map(download),
    ]);
    python.unpackArchive(bundle, "zip", { extractDir: "/validator" });
    python.FS.mkdir("/validator/sheet");
    Object.keys(tabs).forEach((tab, index) => {
      python.FS.writeFile("/validator/sheet/" + tab + ".csv", sheets[index]);
    });
    for (const [tab, rows] of await hunts) {
      if (rows) python.FS.writeFile("/validator/sheet/" + tab + ".csv", rows);
    }
    python.runPython(`
import sys
sys.path.insert(0, "/validator/scripts")
from status_validation import LiveCheck
live_check = LiveCheck()
`);
    // Load the contract dependency only after a trail or hunt check passes.
    if (python.runPython("live_check.needs_contract")) {
      await python.loadPackage("micropip");
      await python.runPythonAsync(`
import micropip
await micropip.install(live_check.requirement)
`);
    }
    self.postMessage(JSON.parse(python.runPython("live_check.result()")));
  } catch (error) {
    console.error("Live Sheet validation failed", error);
    self.postMessage({ unavailable: true });
  }
};
