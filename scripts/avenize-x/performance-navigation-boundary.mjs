import {isAllowedMainFrameNavigation} from "./performance-metrics.mjs";

/** Enforce same-origin policy for top-level navigations in the read-only benchmark. */
export async function installMainFrameNavigationBoundary(page, expectedOrigin) {
  await page.route("**/*", route => {
    const request = route.request();
    if (request.isNavigationRequest()
        && request.frame() === page.mainFrame()
        && !isAllowedMainFrameNavigation(request.url(), expectedOrigin)) {
      return route.abort("blockedbyclient");
    }
    return route.continue();
  });
}
