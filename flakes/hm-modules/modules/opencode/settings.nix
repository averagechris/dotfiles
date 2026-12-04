{
  lib,
  pkgs,
}: let
  compactionInputLimit = 370000;
  compactionBuffer = 20000;
  compactionOutputReserve = 128000;
  # V2 compacts at min(input - buffer, context - max(output, buffer)). The
  # catalog context limits for these models exceed the second term, so the
  # deliberately lowered input ceiling makes the first term exactly 350k.
  compactionThreshold =
    lib.min
    (compactionInputLimit - compactionBuffer)
    (1000000 - lib.max compactionOutputReserve compactionBuffer);
  locallyCompactedModels = [
    "~openai/gpt-sol-latest"
    "~openai/gpt-astra-latest"
    "~openai/gpt-luna-latest"
    "~anthropic/claude-fable-latest"
    "anthropic/claude-opus-5.5"
    # Resumed subagent sessions retain their original model IDs.
    "openai/gpt-5.6-sol"
    "openai/gpt-5.6-luna"
    "anthropic/claude-fable-5.1"
  ];
  npxMcp = pkgs.writeShellApplication {
    name = "opencode-npx-mcp";
    runtimeInputs = [pkgs.nodejs];
    text = ''
      exec npx "$@"
    '';
  };
  # The shell scanner supplies command text. Match common literal spellings
  # of destructive operations while leaving routine recursive cleanup alone.
  protectedRemovalTargets =
    lib.concatMap (target: [target "'${target}'" ''"${target}"'']) [
      "/"
      "//"
      "///"
      "/.."
      "."
      "./"
      ".//"
      ".."
      "../"
      "./.."
      "/Users/chris"
      "/Users/chris/"
      "/home/chris"
      "/home/chris/"
    ]
    ++ lib.concatMap (target: [target ''"${target}"'' ''"${target}/"'']) [
      "$PWD"
      "$HOME"
      "\${PWD}"
      "\${HOME}"
    ]
    ++ [
      "~"
      "~/"
      "~/.."
      "$PWD/"
      "$HOME/"
      # OpenCode cannot escape a literal *. Match /* and one-character paths
      # directly under / without matching one-character workspace paths.
      "/?"
    ];
  removalPatterns = map (target: "rm -* ${target} *") protectedRemovalTargets;
  destructiveShellPatterns =
    removalPatterns
    ++ [
      "mkfs *"
      "mkfs.*"
      "newfs *"
      "newfs_*"
      "diskutil eraseDisk *"
      "diskutil eraseVolume *"
      "diskutil partitionDisk *"
      "diskutil zeroDisk *"
      "diskutil secureErase *"
      "diskutil reformat *"
      "diskutil apfs deleteContainer *"
      "dd *of=/dev/disk*"
      "dd *of=/dev/rdisk*"
      "dd *of=/dev/sd*"
      "dd *of=/dev/vd*"
      "dd *of=/dev/nvme*"
      "dd *of=/dev/mmcblk*"
      "wipefs -a*"
      "wipefs --all *"
      "blkdiscard *"
    ];
  confirmDestructiveShell = map (resource: {
    action = "shell";
    effect = "ask";
    inherit resource;
  }) (lib.concatMap (prefix: map (pattern: "${prefix}${pattern}") destructiveShellPatterns) ["" "sudo " "sudo -* " "doas " "doas -* "]);
in
  assert lib.assertMsg (compactionThreshold == 350000) "OpenCode compaction threshold must remain 350k tokens";
  assert lib.assertMsg (230000 < compactionThreshold) "230k-token OpenCode sessions must remain below automatic compaction"; {
    default_agent = "build";

    # Upstream defaults to 1, which lets only primary sessions delegate. Permit
    # one deliberate nested handoff while keeping deeper delegation bounded.
    experimental.subagent_depth = 2;

    # Use V2's local summary compaction. OpenRouter does not support native
    # provider compaction, and setting only limit.input preserves every catalog
    # model's truthful context/output limits, ID, and capabilities.
    compaction = {
      auto = true;
      keep.tokens = 15000;
      buffer = compactionBuffer;
    };
    warming = false;
    providers.openrouter.models = lib.genAttrs locallyCompactedModels (_: {
      limit.input = compactionInputLimit;
      compaction.mode = "local";
    });

    # Keep the built-in exploration prompt and tools, but use a fast model with
    # enough reasoning for cross-file codebase research.
    agents.explore = {
      model = "openrouter/~openai/gpt-luna-latest#medium";
    };

    # OpenCode checks cwd and directories inferred from a shell command
    # separately from the command itself.
    permissions =
      [
        {
          action = "external_directory";
          resource = "*";
          effect = "allow";
        }
      ]
      ++ confirmDestructiveShell;

    # MCP Servers - External tool integrations
    mcp.servers = {
      # Context7 - Search documentation for various tools and frameworks
      context7 = {
        type = "remote";
        url = "https://mcp.context7.com/mcp";
        disabled = true;
      };

      # CircleCI - Pipeline, workflow, and build insights
      # Requires CIRCLECI_TOKEN in the environment when enabled.
      circleci = {
        type = "local";
        command = [
          (lib.getExe npxMcp)
          "-y"
          "@circleci/mcp-server-circleci@latest"
        ];
        disabled = true;
      };

      chrome-dev-tools = {
        type = "local";
        command = [
          (lib.getExe npxMcp)
          "-y"
          "chrome-devtools-mcp@latest"
          "--autoConnect"
        ];
        disabled = true;
      };

      datadog = {
        type = "remote";
        url = "https://mcp.datadoghq.com/v1/mcp?toolsets=all";
        disabled = true;
      };

      # Grep by Vercel - Search code examples on GitHub
      gh-grep = {
        type = "remote";
        url = "https://mcp.grep.app";
        disabled = true;
      };

      # Gander - live jj code review session (routes to the workspace's
      # running gander TUI by cwd; snapshot fallback without one). Fails
      # harmlessly at startup outside jj repos.
      gander = {
        type = "local";
        command = ["gander" "mcp"];
        disabled = true;
      };

      github = {
        type = "remote";
        url = "https://api.githubcopilot.com/mcp/";
        disabled = true;
      };

      # Playwright - Browser automation MCP server
      playwright = {
        type = "local";
        command = [
          (lib.getExe npxMcp)
          "-y"
          "@playwright/mcp@latest"
        ];
        disabled = true;
      };

      # Notion - Hosted remote MCP with OAuth support
      notion = {
        type = "remote";
        url = "https://mcp.notion.com/mcp";
        oauth = {};
        disabled = true;
      };

      # Serena - Semantic code retrieval/editing tools for large codebases
      # Upstream currently recommends launching via uvx from the Git repository.
      serena = {
        type = "local";
        command = [
          (lib.getExe' pkgs.uv "uvx")
          "--from"
          "git+https://github.com/oraios/serena"
          "serena"
          "start-mcp-server"
        ];
        disabled = true;
      };

      # Sentry - Hosted remote MCP with OAuth support
      sentry = {
        type = "remote";
        url = "https://mcp.sentry.dev/mcp";
        oauth = {};
        disabled = true;
      };
    };
  }
