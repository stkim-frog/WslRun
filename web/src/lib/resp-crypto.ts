// 응답 데이터 E2EE — 클라이언트 전용 (WebCrypto ECDH P-256 + AES-256-GCM)
// 초대자 단말에서 키쌍 생성: public key는 invitation.response_pubkey(공개),
// private key는 생성자 기기 localStorage에만 보관.
// 참여자는 {별명,status}를 ECIES로 암호화해 업로드 — 서버는 ciphertext만 봄.
// 앱(Flutter cryptography)과 동일 규격:
//   blob = ephPubRaw(65B) || nonce(12B) || ciphertext||tag(16B)  → base64url
//   shared = ECDH(eph, organizer) → SHA-256(shared) → AES-256-GCM 키
import { b64UrlToBytes, bufToB64Url } from "./e2ee";

export const RESPKEY_PENDING = "wslrun:respkey:pending";
export const respKeyStorageKey = (ref: string) => `wslrun:respkey:${ref}`;
export const RESPONDENT_KEY_PREFIX = "wslrun:respondent:";
export const respondentKeyStorageKey = (ref: string) =>
  `${RESPONDENT_KEY_PREFIX}${ref}`;

const ECDH_PARAMS = { name: "ECDH", namedCurve: "P-256" } as const;
const PUB_LEN = 65; // uncompressed point 0x04||x||y
const NONCE_LEN = 12;

// ---------- 키쌍 ----------
export interface ResponseKeyPair {
  privateJwk: JsonWebKey; // localStorage 보관용 (추출 가능 키만)
  publicB64: string; // raw 65B uncompressed point, base64url
}

export async function generateResponseKeyPair(): Promise<ResponseKeyPair> {
  const pair = await crypto.subtle.generateKey(ECDH_PARAMS, true, [
    "deriveBits",
  ]);
  const [pubRaw, privJwk] = await Promise.all([
    crypto.subtle.exportKey("raw", pair.publicKey),
    crypto.subtle.exportKey("jwk", pair.privateKey),
  ]);
  return { privateJwk: privJwk, publicB64: bufToB64Url(pubRaw) };
}

export function importPrivateKey(jwk: JsonWebKey): Promise<CryptoKey> {
  return crypto.subtle.importKey(
    "jwk",
    jwk,
    ECDH_PARAMS,
    false,
    ["deriveBits"],
  );
}

export function importPublicKey(raw: Uint8Array): Promise<CryptoKey> {
  return crypto.subtle.importKey(
    "raw",
    raw as Uint8Array<ArrayBuffer>,
    ECDH_PARAMS,
    false,
    [],
  );
}

// ---------- 키 도출 ----------
async function deriveAesKey(
  sharedBits: ArrayBuffer,
  usage: "encrypt" | "decrypt",
): Promise<CryptoKey> {
  const hash = await crypto.subtle.digest("SHA-256", sharedBits);
  return crypto.subtle.importKey("raw", hash, "AES-GCM", false, [usage]);
}

// ---------- 암호화 (참여자 → 초대자) ----------
export interface ResponsePayload {
  a: string; // 별명
  s: "attend" | "decline" | "maybe";
  m?: string; // 선택적 메시지 (최대 200자)
}

export async function encryptResponse(
  organizerPubB64: string,
  payload: ResponsePayload,
): Promise<string> {
  const organizerPub = await importPublicKey(b64UrlToBytes(organizerPubB64));
  const eph = await crypto.subtle.generateKey(ECDH_PARAMS, true, [
    "deriveBits",
  ]);
  const [ephPubRaw, sharedBits] = await Promise.all([
    crypto.subtle.exportKey("raw", eph.publicKey),
    crypto.subtle.deriveBits(
      { name: "ECDH", public: organizerPub },
      eph.privateKey,
      256,
    ),
  ]);
  const aes = await deriveAesKey(sharedBits, "encrypt");
  const nonce = crypto.getRandomValues(new Uint8Array(new ArrayBuffer(NONCE_LEN)));
  const ct = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv: nonce },
      aes,
      new TextEncoder().encode(JSON.stringify(payload)),
    ),
  );
  const blob = new Uint8Array(
    new ArrayBuffer(PUB_LEN + NONCE_LEN + ct.length),
  );
  blob.set(new Uint8Array(ephPubRaw), 0);
  blob.set(nonce, PUB_LEN);
  blob.set(ct, PUB_LEN + NONCE_LEN);
  return bufToB64Url(blob);
}

// ---------- 복호화 (초대자) ----------
export async function decryptResponse(
  privateJwk: JsonWebKey,
  blobB64: string,
): Promise<ResponsePayload | null> {
  try {
    const blob = b64UrlToBytes(blobB64);
    if (blob.length < PUB_LEN + NONCE_LEN + 16) return null;
    const ephPubRaw = blob.slice(0, PUB_LEN);
    const nonce = blob.slice(PUB_LEN, PUB_LEN + NONCE_LEN);
    const ct = blob.slice(PUB_LEN + NONCE_LEN);

    const priv = await importPrivateKey(privateJwk);
    const ephPub = await importPublicKey(ephPubRaw);
    const sharedBits = await crypto.subtle.deriveBits(
      { name: "ECDH", public: ephPub },
      priv,
      256,
    );
    const aes = await deriveAesKey(sharedBits, "decrypt");
    const plain = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv: nonce as Uint8Array<ArrayBuffer> },
      aes,
      ct as Uint8Array<ArrayBuffer>,
    );
    const parsed = JSON.parse(new TextDecoder().decode(plain)) as ResponsePayload;
    if (typeof parsed.a !== "string" || typeof parsed.s !== "string") {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

// ---------- 키/응답자 키 보관 ----------
// 생성 직후 pending → 상세 페이지(관리자 컨텍스트)에서 ref 키로 이관.
export function adoptPendingResponseKey(ref: string): void {
  const pending = window.localStorage.getItem(RESPKEY_PENDING);
  if (!pending) return;
  window.localStorage.setItem(respKeyStorageKey(ref), pending);
  window.localStorage.removeItem(RESPKEY_PENDING);
}

export function getResponsePrivateJwk(ref: string): JsonWebKey | null {
  try {
    const raw = window.localStorage.getItem(respKeyStorageKey(ref));
    return raw ? (JSON.parse(raw) as JsonWebKey) : null;
  } catch {
    return null;
  }
}

export function saveResponsePrivateJwk(ref: string, jwk: JsonWebKey): void {
  window.localStorage.setItem(respKeyStorageKey(ref), JSON.stringify(jwk));
}

// 응답자 dedup 키 — 기기 로컬 랜덤 UUID (개인정보 아님, 재응답 시 같은 행 upsert)
export function getOrCreateRespondentKey(ref: string): string {
  const key = respondentKeyStorageKey(ref);
  let v = window.localStorage.getItem(key);
  if (!v) {
    v = crypto.randomUUID();
    window.localStorage.setItem(key, v);
  }
  return v;
}
