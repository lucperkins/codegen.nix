# protoc-gen-buffa and protoc-gen-buffa-packaging, built from source.
# https://github.com/anthropics/buffa
{
  lib,
  rustPlatform,
  src,
  version,
}:

rustPlatform.buildRustPackage {
  pname = "protoc-gen-buffa";
  inherit version src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  cargoBuildFlags = [
    "--package"
    "protoc-gen-buffa"
    "--package"
    "protoc-gen-buffa-packaging"
  ];

  # The workspace test suite needs protoc, buf, and network-free fixtures that
  # aren't worth wiring up here; nuf's checks exercise the plugins instead.
  doCheck = false;

  meta = {
    description = "protoc plugins for generating Rust code with buffa";
    homepage = "https://github.com/anthropics/buffa";
    license = lib.licenses.asl20;
    mainProgram = "protoc-gen-buffa";
  };
}
