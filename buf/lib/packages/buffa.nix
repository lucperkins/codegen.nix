# protoc-gen-buffa and protoc-gen-buffa-packaging, built from source.
# https://github.com/anthropics/buffa
{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:

rustPlatform.buildRustPackage rec {
  pname = "protoc-gen-buffa";
  version = "0.9.2";

  src = fetchFromGitHub {
    owner = "anthropics";
    repo = "buffa";
    tag = "v${version}";
    hash = "sha256-D0PWwALMdZ9NeAdfvOmiygrRQRGUrb45JzbndPPLgW0=";
  };

  cargoHash = "sha256-V7Oh4z4MLPazA/KZlsxMEsOZbewyPsvbwJ6QVgsoz/0=";

  cargoBuildFlags = [
    "--package"
    "protoc-gen-buffa"
    "--package"
    "protoc-gen-buffa-packaging"
  ];

  # The workspace test suite needs protoc, buf, and network-free fixtures that
  # aren't worth wiring up here; codegen.nix's checks exercise the plugins instead.
  doCheck = false;

  meta = {
    description = "protoc plugins for generating Rust code with buffa";
    homepage = "https://github.com/anthropics/buffa";
    license = lib.licenses.asl20;
    mainProgram = "protoc-gen-buffa";
  };
}
