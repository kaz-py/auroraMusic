import { describe, expect, it } from "vitest";

import { CHECKS } from "../src/db/checks";
import { TABLE_POLICIES } from "../src/db/policies";
import { SQL } from "../src/db/sql";

const rawSources = import.meta.glob("/src/**/*.ts", {
  query: "?raw",
  import: "default",
  eager: true,
}) as Record<string, string>;

const rawMigrations = import.meta.glob("/migrations/*.sql", {
  query: "?raw",
  import: "default",
  eager: true,
}) as Record<string, string>;

const OWNER_PREDICATE = /\b(user_id|from_id|to_id|host_id)\s*=\s*\?\d?/;
const OWNER_INSERT =
  /INSERT\s+INTO\s+\w+\s*\([^)]*\b(user_id|from_id|host_id)\b/is;

function tablesInMigration(): string[] {
  const statements = Object.values(rawMigrations).join("\n");
  const created = new Set(
    [...statements.matchAll(/CREATE TABLE (\w+)/g)].map(
      (match) => match[1] as string,
    ),
  );
  for (const match of statements.matchAll(/DROP TABLE (\w+)/g)) {
    created.delete(match[1] as string);
  }
  return [...created].sort();
}

describe("database isolation policy", () => {
  it("has a policy entry for every table and no orphan entries", () => {
    expect(tablesInMigration()).toEqual(Object.keys(TABLE_POLICIES).sort());
  });

  it("keeps all SQL inside src/db and inside the named registry", () => {
    for (const [path, source] of Object.entries(rawSources)) {
      if (path.startsWith("/src/db/")) {
        const unregistered = [
          ...source.matchAll(/\.(?:prepare|exec)\(\s*(?!SQL\.|CHECKS\.)/g),
        ];
        expect(
          unregistered,
          `${path} uses a SQL literal instead of the registry`,
        ).toHaveLength(0);
        for (const match of source.matchAll(/SQL\.([A-Za-z0-9_]+)\.sql/g)) {
          expect(
            Object.prototype.hasOwnProperty.call(SQL, match[1] as string),
            `${path} references unknown SQL.${match[1]}`,
          ).toBe(true);
        }
      } else {
        expect(
          /\.prepare\s*\(/.test(source),
          `${path} prepares raw SQL outside src/db`,
        ).toBe(false);
      }
    }
  });

  it("tags every statement that touches user data", () => {
    for (const [name, query] of Object.entries(SQL)) {
      expect(query.tables.length, `${name} must declare its tables`).toBeGreaterThan(0);
      for (const table of query.tables) {
        expect(TABLE_POLICIES).toHaveProperty(table);
      }
      if (query.policy.kind === "owner") {
        expect(
          OWNER_PREDICATE.test(query.sql) || OWNER_INSERT.test(query.sql),
          `${name} lacks a user_id/owner predicate`,
        ).toBe(true);
      } else if (query.policy.kind === "check") {
        expect(query.policy.checks.length, `${name} needs a check`).toBeGreaterThan(0);
        for (const check of query.policy.checks) {
          expect(CHECKS).toHaveProperty(check);
        }
      } else if (query.policy.kind === "public") {
        expect(query.tables).toEqual(["profiles"]);
        expect(query.sql).not.toMatch(/\bupdated_at\b/);
      } else {
        expect(query.policy.reason.length).toBeGreaterThan(0);
        expect(query.sql.trim().toUpperCase().startsWith("DELETE")).toBe(true);
      }
    }
  });

  it("keeps every check parameterized and declared", () => {
    for (const [name, check] of Object.entries(CHECKS)) {
      expect(check.tables.length, `${name} must declare its tables`).toBeGreaterThan(0);
      for (const table of check.tables) {
        expect(TABLE_POLICIES).toHaveProperty(table);
      }
      expect(check.sql).not.toContain("${");
      expect(check.description.length).toBeGreaterThan(10);
    }
  });
});
