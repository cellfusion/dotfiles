return {
  "olimorris/codecompanion.nvim",
  version = "20.3.0",
  opts = {
    adapters = {
      acp = {
        omp = function()
          return {
            name = "omp",
            formatted_name = "OMP",
            type = "acp",
            roles = { llm = "assistant", user = "user" },
            commands = { default = { "omp", "acp" } },
            defaults = { mcpServers = {}, timeout = 20000 },
            parameters = {
              protocolVersion = 1,
              clientCapabilities = {
                fs = { readTextFile = true, writeTextFile = true },
              },
            },
            handlers = {
              request = {
                build_messages = require("codecompanion.adapters.acp.helpers").build_messages,
              },
            },
          }
        end,
      },
    },
    interactions = {
      chat = { adapter = "omp" },
      inline = {
        adapter = { name = "omp", model = "openai-codex/gpt-6-luna" },
      },
    },
  },
  dependencies = {
    "nvim-lua/plenary.nvim",
    "nvim-treesitter/nvim-treesitter",
  },
}
