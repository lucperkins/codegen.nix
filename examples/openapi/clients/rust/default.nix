{ lib, rustPlatform }:

rustPlatform.buildRustPackage {
  pname = "todos-rust";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
      ./todo-client
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  meta = {
    description = "Todo API client in Rust (openapi-generator)";
    mainProgram = "todos-rust";
  };
}
