// JPEG header with a private APP1 segment, a frame and a scan.
export function scanPhoto(source: "bottle" | "menu" | "album") {
  return {
    id: crypto.randomUUID(),
    source,
    consent_version: "scan-v1",
    captured_at: "2026-12-01T01:02:03Z",
    jpeg: btoa(
      "\xff\xd8\xff\xe1\x00\x05GPS" +
        "\xff\xc0\x00\x0b\x08\x00\x0a\x00\x08\x01\x01\x11\x00" +
        "\xff\xda\x00\x08\x01\x01\x00\x00\x3f\x00\x2a" +
        "\xff\xfe\x00\x05GPS\xff\xd9",
    ),
  };
}
