# Starts the server on localhost inside the build sandbox and runs each client
# against it. Each client adds a todo, completes it, lists the completed todos,
# and deletes it, so the server's list is empty again before the next client
# runs and every client's output is the same but for its name.
{
  lib,
  runCommand,
  server,
  clients,
}:

runCommand "todos-integration"
  {
    # On macOS, the sandbox blocks localhost unless this is set.
    __darwinAllowLocalNetworking = true;
  }
  ''
    export HOME="$TMPDIR"
    # Nix points this at a file that doesn't exist, which httpx (Python) fails
    # on even for plain HTTP.
    unset SSL_CERT_FILE NIX_SSL_CERT_FILE

    # PORT=0 picks a free port, which the server prints.
    PORT=0 ${lib.getExe server} > server.log 2>&1 &
    trap 'kill $!' EXIT
    for _ in $(seq 100); do
      grep -q 'listening on' server.log && break
      sleep 0.1
    done
    export TODOS_URL="$(grep -o 'http://[^ ]*' server.log)"
    [ -n "$TODOS_URL" ] || { cat server.log >&2; exit 1; }
    echo "server: $TODOS_URL"

    check() {
      local name="$1" client="$2"
      printf '%s\n' \
        "created Write the $name client" \
        "[x] Write the $name client (HIGH, due 2027-01-15)" \
        "deleted: true" > expected
      "$client" > actual
      echo "--- $name"
      cat actual
      diff -u expected actual
    }
    check Go ${lib.getExe clients.todos-client-go}
    check Python ${lib.getExe clients.todos-client-python}
    check Rust ${lib.getExe clients.todos-client-rust}

    touch "$out"
  ''
