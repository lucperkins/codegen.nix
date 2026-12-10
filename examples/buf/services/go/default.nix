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
  vendorHash = "sha256-M1FEY00jrwMSwhcTsH9fOZViImd1cZB5caLTdE1+rOA=";
  env.CGO_ENABLED = 0;
  meta = {
    description = "TodoService backend in Go (connect-go)";
    mainProgram = "todos";
  };
}
