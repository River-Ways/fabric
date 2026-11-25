// Emits reviewable package-lock deltas after a non-forced `npm audit fix --package-lock-only` run.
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

console.log("LOCKFILE_SUMMARY " + JSON.stringify({
  lockfileVersion: after.lockfileVersion,
  added: added.length,
  removed: removed.length,
  changed: changed.length,
}));

function emit(tag, key, value) {
  const {
    dependencies = {},
    optionalDependencies = {},
    peerDependencies = {},
    peerDependenciesMeta = {},
    bin,
    engines,
    os,
    cpu,
    funding,
    ...metadata
  } = value;
  console.log(tag + "_META " + JSON.stringify([key, metadata]));
  console.log(tag + "_BUILD " + JSON.stringify([key, { bin, engines, os, cpu, funding }]));
  console.log(tag + "_DEPS " + JSON.stringify([key, {
    dependencies,
    optionalDependencies,
    peerDependencies,
    peerDependenciesMeta,
  }]));
}
for (const [key, value] of added) emit("LOCK_ADDED", key, value);
for (const key of removed) console.log("LOCK_REMOVED " + key);
for (const [key, value] of changed) emit("LOCK_CHANGED", key, value);
