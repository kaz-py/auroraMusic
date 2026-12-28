/** Small helpers shared by the scoped query classes. */

export function escapeLikePrefix(value: string): string {
  return value.replace(/[\\%_]/g, (character) => `\\${character}`);
}

export function changesOf(result: D1Result<unknown> | undefined): number {
  return result?.meta.changes ?? 0;
}

export function firstRow<T>(result: D1Result<unknown> | undefined): T | null {
  const rows = result?.results as T[] | undefined;
  return rows && rows.length > 0 ? (rows[0] ?? null) : null;
}

export function isUniqueViolation(error: unknown): boolean {
  return (
    error instanceof Error &&
    /UNIQUE constraint failed/i.test(error.message)
  );
}

export function isForeignKeyViolation(error: unknown): boolean {
  return (
    error instanceof Error &&
    /FOREIGN KEY constraint failed/i.test(error.message)
  );
}
