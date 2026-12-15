export function isPrivateIPv4(address: string): boolean {
  const parts = address.split(".").map(Number);
  if (parts.length !== 4 || parts.some((part) => !Number.isInteger(part) || part < 0 || part > 255)) {
    return true;
  }

  const [a, b, c] = parts;
  return a === 0 || a === 10 || a === 127 || a >= 224 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && (b === 0 || b === 168 || (b === 88 && c === 99))) ||
    (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) ||
    (a === 203 && b === 0 && c === 113);
}

export function isPublicIPv6(address: string): boolean {
  const value = address.toLowerCase().replace(/^\\[|\\]$/g, "");
  if (value.includes(".")) return false;

  const halves = value.split("::");
  if (halves.length > 2) return false;
  const left = halves[0] ? halves[0].split(":") : [];
  const right = halves.length === 2 && halves[1] ? halves[1].split(":") : [];
  const missing = 8 - left.length - right.length;
  if ((halves.length === 1 && missing !== 0) || (halves.length === 2 && missing < 1)) {
    return false;
  }

  const groups = [
    ...left,
    ...Array(halves.length === 2 ? missing : 0).fill("0"),
    ...right
  ].map((part) => {
    if (!/^[0-9a-f]{1,4}$/.test(part)) return -1;
    return Number.parseInt(part, 16);
  });

  if (groups.length !== 8 || groups.some((part) => part < 0)) return false;
  if (groups[0] < 0x2000 || groups[0] > 0x3fff) return false;

  if (groups[0] === 0x2001 && groups[1] <= 0x01ff) return false;
  if (groups[0] === 0x2001 && groups[1] === 0x0db8) return false;
  if (groups[0] === 0x2001 && groups[1] === 0x0002 && groups[2] === 0) return false;
  if (groups[0] === 0x2001 && (groups[1] & 0xfff0) === 0x0020) return false;
  if (groups[0] === 0x2002) return false;
  if (groups[0] === 0x3fff && (groups[1] & 0xfff0) === 0) return false;
  return true;
}

export function isPublicAddress(address: string): boolean {
  const value = address.replace(/^\\[|\\]$/g, "");
  return value.includes(":") ? isPublicIPv6(value) : !isPrivateIPv4(value);
}

export function parsePublicMonitorTarget(target: string): URL {
  let url: URL;
  try {
    url = new URL(target);
  } catch {
    throw new Error("INVALID_TARGET");
  }

  if (!["http:", "https:"].includes(url.protocol) || url.username || url.password) {
    throw new Error("INVALID_TARGET");
  }

  const hostname = url.hostname.toLowerCase().replace(/^\\[|\\]$/g, "").replace(/\\.$/, "");
  if (
    !hostname ||
    hostname === "localhost" ||
    hostname.endsWith(".localhost") ||
    hostname.endsWith(".local") ||
    hostname.endsWith(".internal") ||
    hostname.endsWith(".test") ||
    hostname.endsWith(".invalid") ||
    hostname === "metadata.google.internal"
  ) {
    throw new Error("PRIVATE_TARGET_BLOCKED");
  }

  if (/^[0-9.]+$/.test(hostname) || hostname.includes(":")) {
    if (!isPublicAddress(hostname)) throw new Error("PRIVATE_TARGET_BLOCKED");
  }

  return url;
}
