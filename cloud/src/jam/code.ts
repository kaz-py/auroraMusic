import { JAM_ALPHABET } from "../validation";

const CODE_LENGTH = 6;

/** 32-symbol unambiguous alphabet: no I, O, 0 or 1. */
export function generateRoomCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
  let code = "";
  for (const byte of bytes) {
    code += JAM_ALPHABET[byte % JAM_ALPHABET.length];
  }
  return code;
}
