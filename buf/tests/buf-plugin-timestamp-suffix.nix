# Buf's example check plugin: the TIMESTAMP_SUFFIX lint rule requires
# google.protobuf.Timestamp fields to end in a suffix (option
# `timestamp_suffix`, default "_time"). Used to test check plugins.
{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule rec {
  pname = "buf-plugin-timestamp-suffix";
  version = "0.9.0";
  src = fetchFromGitHub {
    owner = "bufbuild";
    repo = "bufplugin-go";
    tag = "v${version}";
    hash = "sha256-anpC/mE8vN7I1OJxS3Q/qkX7iA5XpuoxE6bHrazChv0=";
  };
  vendorHash = "sha256-vD0mkMvH8Yc80tdwE5DHnbZ4u+K+FhDiidA0cgSFr5A=";
  subPackages = [ "check/internal/example/cmd/buf-plugin-timestamp-suffix" ];
  doCheck = false;
  meta.mainProgram = "buf-plugin-timestamp-suffix";
}
