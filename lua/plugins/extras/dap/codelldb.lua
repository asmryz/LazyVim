-- C/C++ Debugging support for LazyVim using codelldb
return {
  -- 🧩 Import LazyVim’s built-in DAP system
  { import = "lazyvim.plugins.extras.dap.core" },

  -- 🧱 Ensure codelldb adapter is installed via Mason
  {
    "jay-babu/mason-nvim-dap.nvim",
    dependencies = { "mason-org/mason.nvim", "mfussenegger/nvim-dap" },
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, { "codelldb" })
    end,
  },

  -- ⚙️ Configure DAP for C and C++
  {
    "mfussenegger/nvim-dap",
    optional = true,
    config = function()
      local dap = require("dap")
      local mason_path = vim.fn.stdpath("data") .. "/mason/packages/codelldb/extension/adapter/codelldb"

      dap.adapters.codelldb = {
        type = "server",
        port = "${port}",
        executable = {
          command = mason_path,
          args = { "--port", "${port}" },
        },
      }

      dap.configurations.c = {
        {
          name = "🔹 Compile & Debug C Program",
          type = "codelldb",
          request = "launch",
          program = function()
            local file = vim.fn.expand("%:p")
            local output = vim.fn.expand("%:p:r")
            vim.cmd("w") -- save file
            local compile_cmd = string.format("gcc -g '%s' -o '%s'", file, output)
            print("⚙️ Compiling: " .. compile_cmd)
            vim.fn.system(compile_cmd)
            return output
          end,
          cwd = "${workspaceFolder}",
          stopOnEntry = false,
          terminal = "integrated",
        },
      }

      dap.configurations.cpp = dap.configurations.c
      -- Visual signs in the gutter
      vim.fn.sign_define("DapBreakpoint", { text = "🔴", texthl = "DebugBreakpoint" })
      vim.fn.sign_define("DapBreakpointCondition", { text = "🟡", texthl = "DebugBreakpoint" })
      vim.fn.sign_define("DapLogPoint", { text = "🟢", texthl = "DebugBreakpoint" })
      vim.fn.sign_define("DapStopped", { text = "➡️", texthl = "DebugPC", linehl = "DebugPC" })
    end,
  },

  -- 🧠 Optional: Inline variable text during debug
  {
    "theHamsta/nvim-dap-virtual-text",
    opts = {},
  },
}
