{ lib, rustPlatform }:

rustPlatform.buildRustPackage {
  pname = "todos-server";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
      ./todo-server-sdk
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  meta = {
    description = "Todo API server in Rust (smithy-rs)";
    mainProgram = "todos-server";
  };
}
