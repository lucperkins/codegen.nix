{ lib, rustPlatform }:

rustPlatform.buildRustPackage {
  pname = "todos-client-rust";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  meta = {
    description = "Client for the todo API in Rust (graphql-client)";
    mainProgram = "todos";
  };
}
