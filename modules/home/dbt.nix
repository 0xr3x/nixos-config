{ pkgs, lib, ... }:

let
  source = (builtins.fromJSON (builtins.readFile ../../packages/sources.json)).dbt;

  # dbt Fusion (Rust CLI with built-in `dbt lsp`) — not in nixpkgs.
  # Run `./bump-versions.sh` to check and bump `packages/sources.json`.
  dbt = pkgs.stdenv.mkDerivation {
    pname = "dbt";
    inherit (source) version;

    src = pkgs.fetchurl {
      inherit (source) url hash;
    };

    # The tarball expands to a single binary at its root, not into a subdirectory.
    sourceRoot = ".";

    nativeBuildInputs = [ pkgs.autoPatchelfHook ];

    # The binary's only non-glibc NEEDED entry is libgcc_s.
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall

      bin=$(find . -type f -perm -u+x -print -quit)
      if [ -z "$bin" ]; then
        echo "dbt: no executable found in tarball" >&2
        exit 1
      fi
      install -Dm755 "$bin" "$out/bin/dbt"

      runHook postInstall
    '';

    meta = {
      description = "dbt Fusion CLI (includes built-in `dbt lsp`)";
      homepage = "https://docs.getdbt.com/docs/fusion/about-fusion";
      license = lib.licenses.unfree;
      sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = "dbt";
    };
  };
in
{
  # dbt Fusion CLI (includes built-in `dbt lsp`) plus project scaffolding helpers.
  home.packages = [
    dbt

    (pkgs.writeShellApplication {
      name = "dbt-new";
      runtimeInputs = [ pkgs.git ];
      text = ''
        project_name="''${1:?Usage: dbt-new <project-name>}"
        if [[ ! "$project_name" =~ ^[A-Za-z0-9_-]+$ ]]; then
          echo "Error: project name must match ^[A-Za-z0-9_-]+$" >&2
          exit 1
        fi

        project_path="$HOME/Documents/dbt/$project_name"
        if [ -d "$project_path" ]; then
          echo "Project already exists at $project_path" >&2
          exit 1
        fi

        mkdir -p "$project_path/models" "$project_path/tests"
        cd "$project_path"

        echo "Creating dbt project: $project_name"

        cat > dbt_project.yml << DBT_EOF
name: "$project_name"
version: '1.0.0'
config-version: 2

profile: "$project_name"

model-paths: ["models"]
analysis-paths: ["analysis"]
test-paths: ["tests"]
seed-paths: ["seeds"]
macro-paths: ["macros"]
snapshot-paths: ["snapshots"]
target-path: "target"
clean-targets:
  - "target"
  - "dbt_packages"

models:
  $project_name:
    +materialized: view
DBT_EOF

        # Register a DuckDB profile without clobbering existing entries
        mkdir -p "$HOME/.dbt"
        touch "$HOME/.dbt/profiles.yml"
        if ! grep -Fqx "$project_name:" "$HOME/.dbt/profiles.yml"; then
          cat >> "$HOME/.dbt/profiles.yml" << PROFILES_EOF

$project_name:
  outputs:
    dev:
      type: duckdb
      path: ./$project_name.duckdb
      threads: 4
  target: dev
PROFILES_EOF
        fi

        git init
        cat > .gitignore << 'GITIGNORE_EOF'
target/
dbt_packages/
*.duckdb
*.duckdb-wal
logs/
GITIGNORE_EOF
        git add .
        git commit -m "Initial dbt project setup"

        echo ""
        echo "Project created at $project_path"
        echo "Next: cd $project_path && dbt build"
      '';
    })

    (pkgs.writeShellApplication {
      name = "dbt-clone-sample";
      runtimeInputs = [ pkgs.git ];
      text = ''
        project_path="$HOME/Documents/dbt/jaffle_shop"
        if [ -d "$project_path" ]; then
          echo "jaffle_shop already exists at $project_path"
          exit 0
        fi

        mkdir -p "$project_path"
        echo "Cloning jaffle_shop sample project..."
        git clone https://github.com/dbt-labs/jaffle_shop.git "$project_path" --depth 1

        echo ""
        echo "jaffle_shop cloned to $project_path"
        echo "Next: cd $project_path && dbt build"
      '';
    })
  ];
}
