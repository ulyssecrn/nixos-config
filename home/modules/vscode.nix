{ config, pkgs, ... }:

{
  programs.vscode = {
    enable = true;
    package = pkgs.vscode;
    profiles = {
      default = {
        extensions = [
          pkgs.vscode-extensions.ms-python.python
          pkgs.vscode-extensions.ms-toolsai.jupyter
          pkgs.vscode-extensions.ms-vscode.cpptools
          pkgs.vscode-extensions.llvm-vs-code-extensions.vscode-clangd
          pkgs.vscode-extensions.jnoortheen.nix-ide
          pkgs.vscode-extensions.mkhl.direnv
          pkgs.vscode-extensions.github.copilot
          pkgs.vscode-extensions.github.copilot-chat
          pkgs.vscode-extensions.james-yu.latex-workshop
          # Remote-SSH. Proprietary MS extension — works only on the official
          # pkgs.vscode build above, not VSCodium. remote-ssh-edit is its
          # companion (edit ~/.ssh/config from the UI). Connecting to our own
          # NixOS hosts also needs the remote to run the VS Code Server, which
          # its prebuilt node won't do unmodified — enable nixos-vscode-server
          # (or nix-ld) on those hosts. Non-NixOS remotes work out of the box.
          pkgs.vscode-extensions.ms-vscode-remote.remote-ssh
          pkgs.vscode-extensions.ms-vscode-remote.remote-ssh-edit
        ] ++ pkgs.vscode-utils.extensionsFromVscodeMarketplace [
          {
            name = "sftp";
            publisher = "natizyskunk";
            version = "1.16.4";
            sha256 = "6SNK3DKBQ+Vk0fxkxq9uKDNRn4ese6RUGb6001i4F5o=";
          }
        ];
        userSettings = {
          # Colour theme + editor fonts/sizes come from Stylix (targets.vscode).
          "window.titleBarStyle" = "custom";
          "explorer.confirmDelete" = false;
          "git.confirmSync" = false;
          "github.copilot.enable" = {
            "*" = false;
          };
          "github.copilot.nextEditSuggestions.enabled" = false;
          "C_Cpp.intelliSenseEngine" = "disabled";
          "jupyter.askForKernelRestart" = false;
        };
      };
    };
  };
  # Copilot Chat BYOK — register genghis's llama.cpp (OpenAI-compatible at
  # :8080/v1) as a "Custom Endpoint" model. Modern BYOK lives in
  # chatLanguageModels.json, not settings.json. apiKey is a throwaway since
  # llama.cpp doesn't authenticate; `genghis` resolves via /etc/hosts.
  # force: VS Code writes this file itself, so HM must take ownership of it.
  home.file.".config/Code/User/chatLanguageModels.json".force = true;
  home.file.".config/Code/User/chatLanguageModels.json".text = builtins.toJSON [
    {
      name = "llama.cpp (genghis)";
      vendor = "customendpoint";
      apiType = "chat-completions";
      apiKey = "sk-no-key-needed";
      models = [
        {
          id = "Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
          name = "Qwen4-35B-A3B (genghis)";
          url = "http://genghis:8080/v1/chat/completions";
          toolCalling = true;
          vision = true;
          maxInputTokens = 163000;  # server -c 196608, minus the output budget
          maxOutputTokens = 32768;  # thinks by default; the answer follows </think>, so 8K came back empty on 3.8
        }
      ];
    }
  ];

  home.packages = with pkgs; [
    antigravity-ide
    code-cursor
  ];
}
