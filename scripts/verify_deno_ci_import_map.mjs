#!/usr/bin/env node
/**
 * Verify the CI-only Deno import-map substitution for esm.sh's byte-unstable
 * tslib@2.8.1 response. npm ci verifies the package tarball via package-lock;
 * this guard pins the package version and local ES module path.
 */
import { readFileSync, existsSync } from 'node:fs'
import { resolve } from 'node:path'

const mapPath = resolve('scripts/deno-ci-import-map.json')
const map = JSON.parse(readFileSync(mapPath, 'utf8'))
const remote = 'https://esm.sh/tslib@2.8.1/denonext/tslib.mjs'
const expectedTarget = '../node_modules/tslib/tslib.es6.mjs'
const packagePath = resolve('node_modules/tslib/package.json')
const modulePath = resolve('node_modules/tslib/tslib.es6.mjs')

if (map.imports?.[remote] !== expectedTarget) {
  throw new Error('Deno CI import map must redirect only the pinned tslib@2.8.1 remote module')
}
const pkg = JSON.parse(readFileSync(packagePath, 'utf8'))
if (pkg.version !== '2.8.1') {
  throw new Error(`Expected lockfile-installed tslib@2.8.1, received ${pkg.version}`)
}
if (!existsSync(modulePath)) {
  throw new Error('Lockfile-installed tslib ES module is missing')
}
console.log('Deno CI tslib integrity guard PASS (npm lockfile package 2.8.1)')
