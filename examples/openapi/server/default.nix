{ lib, buildGoModule }:

buildGoModule {
  pname = "todos-server";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./go.mod
      ./go.sum
      (lib.fileset.fileFilter (f: f.hasExt "go") ./.)
    ];
  };
  vendorHash = "sha256-Pe/q+x1Tmh33j1i3hXlg/1gudch2yPD92HS3o4jMOBo=";
  env.CGO_ENABLED = 0;
  meta = {
    description = "Todo API server in Go (oapi-codegen)";
    mainProgram = "todos-server";
  };
}
