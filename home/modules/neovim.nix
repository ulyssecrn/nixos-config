{ config, pkgs, lazyvim, ... }:

{
  imports = [ lazyvim.homeManagerModules.default ];
  programs.lazyvim = {
    enable = true;

    extras = {
      lang = {
        nix = {
          enable = true;
          installDependencies = true;
        };

        python = {
          enable = true;
          installDependencies = true;
        };

        clangd = {
          enable = true;
          installDependencies = true;
        };

        tex.enable = true;
      };

      ai = {
        sidekick.enable = true;       # side ai window
        copilot.enable = true;        # inline completions
      };
    };

    treesitterParsers = with pkgs.vimPlugins.nvim-treesitter-parsers; [
      nix
      python
      c
      cpp
      make
      latex
      bibtex
    ];

    extraPackages = with pkgs; [
      # LSP servers
      nixd
      pyright
      clang-tools
      texlab

      # Linters
      statix

      # Formatters
      black
      alejandra   # nix

      # Tools
      ripgrep
      rsync
    ];

    config = {
      options = ''
        vim.o.tabstop = 4
        vim.o.expandtab = true
        vim.o.softtabstop = 4
        vim.o.shiftwidth = 4
        vim.g.autoformat = false
        vim.api.nvim_create_autocmd("User", {
          pattern = "VeryLazy",
          callback = function()
            vim.cmd("silent! Copilot disable")
          end,
        })
      '';
    };

    plugins = {
      # Matches home/palette.nix (gruvbox dark medium = the plugin's default
      # contrast). lazyvim-nix only provides the plugins LazyVim itself names, so
      # `dir` points lazy.nvim at the nixpkgs copy instead of a runtime git
      # clone. Snacks derives lazygit's theme from highlight groups; under
      # gruvbox that made every border the brightest fg with no active colour,
      # hence the explicit borders and a subtler selected line.
      colorscheme = ''
        return {
          { dir = "${pkgs.vimPlugins.gruvbox-nvim}", name = "gruvbox.nvim" },
          { "LazyVim/LazyVim", opts = { colorscheme = "gruvbox" } },
          {
            "folke/snacks.nvim",
            opts = {
              lazygit = {
                theme = {
                  activeBorderColor = { fg = "GruvboxOrange", bold = true },
                  inactiveBorderColor = { fg = "Comment" },
                  selectedLineBgColor = { bg = "CursorLine" },
                },
              },
            },
          },
        }
      '';
      # --query-driver lets clangd pull system includes from cross gcc
      # (PlatformIO arm-none-eabi, nix cross wrappers); without it embedded
      # projects can't find <Arduino.h>/newlib even with compile_commands.json.
      # Bare --function-arg-placeholders (LazyVim default) is rejected by clangd 21.
      clangd = ''
        return {
          "neovim/nvim-lspconfig",
          opts = {
            servers = {
              clangd = {
                cmd = {
                  "clangd",
                  "--background-index",
                  "--clang-tidy",
                  "--header-insertion=iwyu",
                  "--completion-style=detailed",
                  "--fallback-style=llvm",
                  "--query-driver=${config.home.homeDirectory}/.platformio/packages/**/bin/*-g*,/nix/store/**/bin/*-gcc,/nix/store/**/bin/*-g++",
                },
              },
            },
          },
        }
      '';
      uv = ''
        return {
          {
            "benomahony/uv.nvim",
            ft = "python",
            opts = {
              keymaps = {
                prefix = "<leader>v",
              },
              picker_integration = true,
            },
          },
          {
            "folke/which-key.nvim",
            opts = {
              spec = {
                { "<leader>v", group = "uv", icon = { icon = "", color = "purple" } },
              },
            },
          },
        }
      '';
      transfer = ''
        return {
          {
            "coffebar/transfer.nvim",
            lazy = true,
            cmd = {
              "TransferInit",
              "DiffRemote",
              "TransferUpload",
              "TransferDownload",
              "TransferDirDiff",
              "TransferRepeat"
            },
            opts = {},
            keys = {
                { "<leader>td", "<cmd>TransferDownload<cr>", desc = "Download from remote" },
                { "<leader>tf", "<cmd>DiffRemote<cr>", desc = "Diff with remote" },
                { "<leader>ti", "<cmd>TransferInit<cr>", desc = "Init Deployment config" },
                { "<leader>tr", "<cmd>TransferRepeat<cr>", desc = "Repeat transfer" },
                { "<leader>tu", "<cmd>TransferUpload<cr>", desc = "Upload to remote" },
            },
          },
          {
            "folke/which-key.nvim",
            opts = {
              spec = {
                { "<leader>t", group = "transfer", icon = "" },
              },
            },
          },
          {
            "folke/snacks.nvim",
            opts = {
              dashboard = {
                preset = {
                  header = [[
                                                                       
                                                                     
       ████ ██████           █████      ██                     
      ███████████             █████                             
      █████████ ███████████████████ ███   ███████████   
     █████████  ███    █████████████ █████ ██████████████   
    █████████ ██████████ █████████ █████ █████ ████ █████   
  ███████████ ███    ███ █████████ █████ █████ ████ █████  
 ██████  █████████████████████ ████ █████ █████ ████ ██████ 
                                                                       
                  ]],
                },
              },
            },
          },
        }
      '';
    };
  };

  # Default editor for git commits, sudoedit, crontab, etc.
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };
}
