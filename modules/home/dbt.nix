{ pkgs, ... }:

{
  # dbt Fusion (CLI + LSP) from the dbt-fusion overlay (flake.nix), plus project scaffolding helpers.
  home.packages = [
    pkgs.dbt
    pkgs.dbt-lsp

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
data-paths: ["data"]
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
