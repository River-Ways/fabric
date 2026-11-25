// The emitted payload is chunked so build logs can carry it without truncation.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";

const before = JSON.parse(execFileSync("git", ["show", "HEAD:package-lock.json"], { encoding: "utf8" }));
const after = JSON.parse(readFileSync("package-lock.json", "utf8"));
const oldPackages = before.packages ?? {};
const newPackages = after.packages ?? {};

const added = Object.keys(newPackages)
  .filter((key) => !(key in oldPackages))
  .map((key) => [key, newPackages[key]]);
const removed = Object.keys(oldPackages).filter((key) => !(key in newPackages));
const changed = Object.keys(newPackages)
  .filter((key) => key in oldPackages && JSON.stringify(oldPackages[key]) !== JSON.stringify(newPackages[key]))
  .map((key) => [key, newPackages[key]]);

const payload = JSON.stringify({
  lockfileVersion: after.lockfileVersion,
  added,
  removed,
  changed,
});
const chunkSize = 140;
for (let offset = 0; offset < payload.length; offset += chunkSize) {
  console.log("LOCKFILE_CHUNK " + (offset / chunkSize) + " " + payload.slice(offset, offset + chunkSize));
}
