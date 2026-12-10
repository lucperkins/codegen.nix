{
  lib,
  python3,
  stdenvNoCC,
  makeWrapper,
}:

let
  # What the generated todo_client package imports.
  python = python3.withPackages (ps: [
    ps.attrs
    ps.httpx
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "todos-python";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.fileFilter (f: f.hasExt "py") ./.;
  };
  nativeBuildInputs = [ makeWrapper ];
  installPhase = ''
    mkdir -p "$out/share/todos" "$out/bin"
    cp -r . "$out/share/todos"
    makeWrapper ${lib.getExe python} "$out/bin/todos-python" \
      --add-flags "$out/share/todos/main.py"
  '';
  meta = {
    description = "Todo API client in Python (openapi-python-client)";
    mainProgram = "todos-python";
  };
}
