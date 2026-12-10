{ lib, buildGoModule }:

buildGoModule {
  pname = "todos-go";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./go.mod
      ./go.sum
      (lib.fileset.fileFilter (f: f.hasExt "go") ./.)
    ];
  };
  vendorHash = "sha256-/ReKqL7T6X+gUQq+3xrrvWy+iE+ptFhkx6r4jAo+xrE=";
  env.CGO_ENABLED = 0;
  postInstall = ''
    mv "$out/bin/todos" "$out/bin/todos-write"
  '';
  meta = {
    description = "Writes a TodoList Cap'n Proto message to stdout, in Go (go-capnp)";
    mainProgram = "todos-write";
  };
}
