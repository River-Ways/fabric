import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const edge = readFileSync(
  resolve(process.cwd(), "supabase/functions/riverways-platform-role/index.ts"),
  "utf8",
);

describe("River Ways platform role management edge boundary", () => {
  it("authenticates the bearer token before using service-role RPCs", () => {
    expect(edge).toContain("admin.auth.getUser(match[1])");
    expect(edge).toContain('"Access-Control-Allow-Methods": "POST, OPTIONS"');
    expect(edge).toContain('if (origin && cors["Access-Control-Allow-Origin"] !== origin)');
    expect(edge).toContain('"origin_not_allowed"');
    expect(edge).toContain("content_type_must_be_json");
    expect(edge).toContain("if (authError || !user)");
    expect(edge).toContain('createClient(url, serviceKey');
  });

  it("checks platform governance with the verified caller JWT", () => {
    expect(edge).toContain('createClient(url, anonKey');
    expect(edge).toContain('"has_riverways_permission"');
    expect(edge).toContain('p_permission: "platform.governance"');
    expect(edge).toContain("permissionError || allowed !== true");
  });

  it("derives actor identity from the verified auth user, never request JSON", () => {
    expect(edge).toContain("p_actor_user_id: user.id");
    expect(edge).not.toMatch(/p_actor_user_id:\s*body\./);
  });

  it("validates role, target, reason, action and request size", () => {
    expect(edge).toContain("ROLES.has(roleKey)");
    expect(edge).toContain("UUID.test(targetUserId)");
    expect(edge).toContain("reason.length < 8 || reason.length > 1000");
    expect(edge).toContain("declaredLength > 4096");
    expect(edge).toContain("readLimitedBody(req, 4096)");
    expect(edge).toContain("await reader.cancel()");
    expect(edge).toContain("payload_too_large");
    expect(edge).toContain('action !== "grant" && action !== "revoke"');
  });

  it("uses the privileged RPC only after the owner permission check", () => {
    const permissionCheck = edge.indexOf('"has_riverways_permission"');
    const privilegedRpc = edge.indexOf("admin.rpc(rpc");
    expect(permissionCheck).toBeGreaterThan(-1);
    expect(privilegedRpc).toBeGreaterThan(permissionCheck);
    expect(edge).toContain('"riverways_grant_platform_role"');
    expect(edge).toContain('"riverways_revoke_platform_role"');
  });
});
