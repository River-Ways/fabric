// The `addchange` and `removed` modes keep each transfer below the log cap.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";

const before = JSON.parse(execFileSync("git", ["show", "HEAD:package-lock.json"], { encoding: "utf8" }));
const after = JSON.parse(readFileSync("package-lock.json", "utf8"));
const oldPackages = before.packages ?? {};
const newPackages = after.packages ?? {};
const fields = [
  "version", "resolved", "integrity", "dev", "optional", "devOptional",
  "hasInstallScript", "inBundle", "link", "engines", "os", "cpu", "bin",
  "dependencies", "optionalDependencies", "peerDependencies", "peerDependenciesMeta",
];
const compact = ([path, value]) => [path, fields.map((field) => value[field] ?? null)];

const added = Object.keys(newPackages)
  .filter((key) => !(key in oldPackages))
  .map((key) => [key, newPackages[key]]);
const removed = Object.keys(oldPackages).filter((key) => !(key in newPackages));
const changed = Object.keys(newPackages)
  .filter((key) => key in oldPackages && JSON.stringify(oldPackages[key]) !== JSON.stringify(newPackages[key]))
  .map((key) => [key, newPackages[key]]);

const part = process.argv[2] ?? "all";
const payload = part === "addchange"
  ? JSON.stringify({ fields, added: added.map(compact), changed: changed.map(compact) })
  : part === "removed"
    ? JSON.stringify({ removed })
    : JSON.stringify({ fields, added: added.map(compact), removed, changed: changed.map(compact) });

const encoded = Buffer.from(payload, "utf8").toString("base64");
const chunkSize = 50;
for (let offset = 0; offset < encoded.length; offset += chunkSize) {
  console.log("LOCKFILE_B64 " + (offset / chunkSize) + " " + encoded.slice(offset, offset + chunkSize));
}
