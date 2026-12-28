import type { TableName } from "./policies";

/**
 * Every SQL statement lives in this folder and is tagged with the isolation
 * rule that makes it safe. A test walks `QUERIES` and fails when a statement
 * touching user data has no owner predicate and no named check.
 */
export type CheckName = "areFriends" | "jamCode" | "roomMember" | "sessionToken";

export type Policy =
  | { readonly kind: "owner" }
  | { readonly kind: "public" }
  | { readonly kind: "check"; readonly checks: readonly CheckName[] }
  | { readonly kind: "maintenance"; readonly reason: string };

export interface QueryDef {
  readonly sql: string;
  readonly policy: Policy;
  readonly tables: readonly TableName[];
}

export function owner(sql: string, ...tables: TableName[]): QueryDef {
  return { sql, policy: { kind: "owner" }, tables };
}

export function publicRead(sql: string, ...tables: TableName[]): QueryDef {
  return { sql, policy: { kind: "public" }, tables };
}

export function checked(
  sql: string,
  checks: readonly CheckName[],
  ...tables: TableName[]
): QueryDef {
  return { sql, policy: { kind: "check", checks }, tables };
}

export function maintenance(
  sql: string,
  reason: string,
  ...tables: TableName[]
): QueryDef {
  return { sql, policy: { kind: "maintenance", reason }, tables };
}
