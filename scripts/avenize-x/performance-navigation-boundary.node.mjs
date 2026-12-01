import test from "node:test";
import assert from "node:assert/strict";
import {installMainFrameNavigationBoundary} from "./performance-navigation-boundary.mjs";

function fixture() {
  const mainFrame = {};
  let handler;
  const page = {
    mainFrame: () => mainFrame,
    route: async (pattern, callback) => { assert.equal(pattern, "**/*"); handler = callback; }
  };
  return {page, mainFrame, invoke: async ({url, navigation=true, frame=mainFrame}) => {
    const outcome = [];
    const route = {
      request: () => ({isNavigationRequest: () => navigation, frame: () => frame, url: () => url}),
      abort: async reason => outcome.push(["abort", reason]),
      continue: async () => outcome.push(["continue"])
    };
    await handler(route);
    return outcome;
  }};
}

test("blocks a cross-origin main-frame navigation and redirect destination", async () => {
  const f=fixture();
  await installMainFrameNavigationBoundary(f.page, "https://avenize.com");
  assert.deepEqual(await f.invoke({url:"https://evil.example/redirect"}), [["abort","blockedbyclient"]]);
});

test("allows normalized same-origin navigation, including explicit default port", async () => {
  const f=fixture();
  await installMainFrameNavigationBoundary(f.page, "https://avenize.com");
  assert.deepEqual(await f.invoke({url:"https://avenize.com:443/pricing"}), [["continue"]]);
});

test("does not block cross-origin subframe or ordinary subresource requests", async () => {
  const f=fixture();
  await installMainFrameNavigationBoundary(f.page, "https://avenize.com");
  assert.deepEqual(await f.invoke({url:"https://third-party.example/frame", frame:{}}), [["continue"]]);
  assert.deepEqual(await f.invoke({url:"https://cdn.example/app.js", navigation:false}), [["continue"]]);
});

test("fails closed for malformed main-frame navigation URLs", async () => {
  const f=fixture();
  await installMainFrameNavigationBoundary(f.page, "https://avenize.com");
  assert.deepEqual(await f.invoke({url:"not a URL"}), [["abort","blockedbyclient"]]);
});
