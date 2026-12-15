import {
  isPrivateIPv4,
  isPublicAddress,
  isPublicIPv6,
  parsePublicMonitorTarget
} from "../_shared/noc-target.ts";

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

function assertEquals<T>(actual: T, expected: T, message: string): void {
  if (actual !== expected) {
    throw new Error(message + ": expected " + String(expected) + ", received " + String(actual));
  }
}

function assertThrows(fn: () => unknown, expectedMessage: string): void {
  try {
    fn();
  } catch (error) {
    assert(error instanceof Error, "Expected an Error instance.");
    assertEquals(error.message, expectedMessage, "Unexpected validation error");
    return;
  }
  throw new Error("Expected function to throw " + expectedMessage);
}

Deno.test("blocks private, loopback, link-local, and reserved IPv4 ranges", () => {
  for (const address of [
    "0.0.0.0",
    "10.0.0.1",
    "100.64.0.1",
    "127.0.0.1",
    "169.254.169.254",
    "172.16.0.1",
    "172.31.255.254",
    "192.0.2.10",
    "192.168.1.1",
    "198.18.0.1",
    "198.51.100.8",
    "203.0.113.9",
    "224.0.0.1",
    "255.255.255.255"
  ]) {
    assert(isPrivateIPv4(address), "Expected IPv4 address to be blocked: " + address);
  }
});

Deno.test("allows representative globally routable IPv4 addresses", () => {
  for (const address of ["1.1.1.1", "8.8.8.8", "93.184.216.34"]) {
    assert(!isPrivateIPv4(address), "Expected public IPv4 address to be allowed: " + address);
    assert(isPublicAddress(address), "Expected public address to pass: " + address);
  }
});

Deno.test("blocks non-global, transition, and documentation IPv6 ranges", () => {
  for (const address of [
    "::1",
    "fc00::1",
    "fd12:3456::1",
    "fe80::1",
    "ff02::1",
    "2001:db8::1",
    "2001:2::1",
    "2002::1",
    "3fff::1",
    "::ffff:7f00:1",
    "not-an-ipv6-address"
  ]) {
    assert(!isPublicIPv6(address), "Expected IPv6 address to be blocked: " + address);
  }
});

Deno.test("allows representative globally routable IPv6 addresses", () => {
  for (const address of ["2001:4860:4860::8888", "2606:4700:4700::1111"]) {
    assert(isPublicIPv6(address), "Expected public IPv6 address to be allowed: " + address);
    assert(isPublicAddress(address), "Expected public address to pass: " + address);
  }
});

Deno.test("rejects unsupported protocols, credentials, and local hostnames", () => {
  assertThrows(() => parsePublicMonitorTarget("ftp://example.com"), "INVALID_TARGET");
  assertThrows(() => parsePublicMonitorTarget("https://user:pass@example.com"), "INVALID_TARGET");

  for (const hostname of [
    "localhost",
    "printer.local",
    "service.internal",
    "target.test",
    "target.invalid",
    "metadata.google.internal"
  ]) {
    assertThrows(
      () => parsePublicMonitorTarget("https://" + hostname),
      "PRIVATE_TARGET_BLOCKED"
    );
  }
});

Deno.test("rejects private IP literals before any network lookup", () => {
  assertThrows(() => parsePublicMonitorTarget("http://127.0.0.1"), "PRIVATE_TARGET_BLOCKED");
  assertThrows(() => parsePublicMonitorTarget("http://169.254.169.254/latest"), "PRIVATE_TARGET_BLOCKED");
  assertThrows(() => parsePublicMonitorTarget("http://[::1]"), "PRIVATE_TARGET_BLOCKED");
  assertThrows(() => parsePublicMonitorTarget("http://[fc00::1]"), "PRIVATE_TARGET_BLOCKED");
});

Deno.test("accepts HTTP and HTTPS public hostnames for DNS validation", () => {
  assertEquals(parsePublicMonitorTarget("https://status.example.com/health").protocol, "https:", "HTTPS target should pass syntax validation");
  assertEquals(parsePublicMonitorTarget("http://status.example.com/health").protocol, "http:", "HTTP target should pass syntax validation");
});
