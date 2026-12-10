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
    ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  meta = {
    description = "Reads a TodoList Cap'n Proto message from stdin and prints it, in Rust (capnproto-rust)";
    mainProgram = "todos-read";
  };
}
