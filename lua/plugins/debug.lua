-- ~/.config/nvim/lua/plugins/debug.lua
return {
  {
    "mfussenegger/nvim-dap",
    -- load when user presses these keys (lazy load on keypress)
    keys = {
      { "<F5>", function() require("dap").continue() end, desc = "DAP: Continue" },
      { "<F6>", function() require("dap").step_into() end, desc = "DAP: Step Into" },
      { "<F7>", function() require("dap").step_out() end, desc = "DAP: Step Out" },
      { "<F8>", function() require("dap").toggle_breakpoint() end, desc = "DAP: Toggle Breakpoint" },
    },
    dependencies = {
      "rcarriga/nvim-dap-ui",
      "theHamsta/nvim-dap-virtual-text",
      "jay-babu/mason-nvim-dap.nvim",
      -- 👇 REQUIRED: Fix for "nvim-dap-ui requires nvim-nio"
      "nvim-neotest/nvim-nio",
    },
    config = function()
      local dap = require("dap")
      local dapui = require("dapui")

      -- Enable verbose logging to help diagnose why sessions stop
      pcall(function()
        dap.set_log_level("DEBUG")
      end)

      require("mason-nvim-dap").setup({
        ensure_installed = { "codelldb" },
        automatic_installation = true,
      })

      dapui.setup()
      require("nvim-dap-virtual-text").setup()

      -- Auto-open/close UI
      dap.listeners.after.event_initialized["dapui_config"] = function() dapui.open() end
      dap.listeners.before.event_terminated["dapui_config"] = function() dapui.close() end
      dap.listeners.before.event_exited["dapui_config"] = function() dapui.close() end

      -- Notify on important events so sessions don't silently stop
      dap.listeners.after.event_terminated["notify_terminated"] = function()
        vim.notify("DAP: session terminated", vim.log.levels.INFO)
      end
      dap.listeners.after.event_exited["notify_exited"] = function()
        vim.notify("DAP: session exited", vim.log.levels.WARN)
      end
      dap.listeners.after.event_stopped["notify_stopped"] = function()
        vim.notify("DAP: stopped - you can step/inspect", vim.log.levels.INFO)
      end

      -- Ensure DAP cleans up (disconnect/terminate) after the debuggee exits or the session terminates.
      -- This prevents the adapter from remaining attached and showing libc internals after program end.
      dap.listeners.after.event_exited["cleanup_disconnect"] = function()
        -- small delay to let adapter send final events
        vim.defer_fn(function()
          pcall(function()
            dap.terminate()
          end)
          pcall(function()
            dap.disconnect()
          end)
          vim.notify("DAP: disconnected after exit", vim.log.levels.DEBUG)
        end, 50)
      end
      dap.listeners.after.event_terminated["cleanup_disconnect"] = function()
        vim.defer_fn(function()
          pcall(function()
            dap.terminate()
          end)
          pcall(function()
            dap.disconnect()
          end)
          vim.notify("DAP: disconnected after terminate", vim.log.levels.DEBUG)
        end, 50)
      end

      -- Extra guard: forcefully terminate/disconnect and close UI/REPL if adapter remains
      local function force_cleanup()
        pcall(function()
          dap.terminate()
        end)
        pcall(function()
          dap.disconnect()
        end)
        pcall(function()
          dapui.close()
        end)
        pcall(function()
          dap.repl.close()
        end)
        vim.notify("DAP: force cleanup executed", vim.log.levels.DEBUG)
      end

      dap.listeners.after.event_exited["force_cleanup"] = function()
        vim.defer_fn(force_cleanup, 60)
      end
      dap.listeners.after.event_terminated["force_cleanup"] = function()
        vim.defer_fn(force_cleanup, 60)
      end

      ----------------------------------------------------------
      -- CodeLLDB adapter + configurations
      ----------------------------------------------------------
      local mason_path = vim.fn.stdpath("data") .. "/mason/packages/codelldb/extension/"
      local codelldb_path = mason_path .. "adapter/codelldb"

      -- Validate codelldb path; fallback to mason's bin location if necessary and warn user
      if vim.fn.executable(codelldb_path) == 0 then
        -- try a common alternative location
        local alt = vim.fn.stdpath("data") .. "/mason/bin/codelldb"
        if vim.fn.executable(alt) == 1 then
          codelldb_path = alt
          vim.notify("DAP: using fallback codelldb at " .. alt, vim.log.levels.WARN)
        else
          vim.notify("DAP: codelldb adapter not found. Please install codelldb via Mason.", vim.log.levels.ERROR)
        end
      end

      dap.adapters.codelldb = {
        type = "server",
        port = "${port}",
        executable = {
          command = codelldb_path,
          args = { "--port", "${port}" },
        },
      }

      dap.configurations.c = {
        {
          name = "Launch (C)",
          type = "codelldb",
          request = "launch",
          program = function()
            local default_exec = vim.fn.getcwd() .. "/a.out"
            if vim.fn.filereadable(default_exec) == 1 then
              return default_exec
            else
              return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/", "file")
            end
          end,
          cwd = "${workspaceFolder}",
          stopOnEntry = true, -- pause on entry so the session doesn't immediately exit
          args = {},
        },
      }

      dap.configurations.cpp = dap.configurations.c

      -- Attach to a running process by PID (useful for debugging already-running binaries)
      table.insert(dap.configurations.c, {
        name = "Attach (PID)",
        type = "codelldb",
        request = "attach",
        pid = function()
          return tonumber(vim.fn.input("PID to attach: "))
        end,
        cwd = "${workspaceFolder}",
      })

      -- Helper command: disassemble a binary with objdump and open in a scratch buffer
      vim.api.nvim_create_user_command("DisassembleBinary", function(opts)
        local target = opts.args
        if target == nil or target == "" then
          target = vim.fn.input("Binary path: ", vim.fn.getcwd() .. "/", "file")
        end
        if target == nil or target == "" then
          vim.notify("No binary provided", vim.log.levels.WARN)
          return
        end
        -- Run objdump -d; fallback to llvm-objdump if not available
        local cmd = "objdump -d " .. vim.fn.shellescape(target)
        if vim.fn.executable("objdump") == 0 and vim.fn.executable("llvm-objdump") == 1 then
          cmd = "llvm-objdump -d " .. vim.fn.shellescape(target)
        end
        local out = vim.fn.systemlist(cmd)
        if vim.v.shell_error ~= 0 then
          vim.notify("Disassembly failed: " .. table.concat(out, "\n"), vim.log.levels.ERROR)
          return
        end
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, out)
        vim.api.nvim_buf_set_option(buf, "filetype", "asm")
        vim.api.nvim_buf_set_option(buf, "bufhidden", "wipe")
        -- Open a floating window with the disassembly
        local width = math.floor(vim.o.columns * 0.8)
        local height = math.floor(vim.o.lines * 0.8)
        local row = math.floor((vim.o.lines - height) / 2)
        local col = math.floor((vim.o.columns - width) / 2)
        vim.api.nvim_open_win(buf, true, {
          relative = "editor",
          width = width,
          height = height,
          row = row,
          col = col,
          style = "minimal",
          border = "single",
        })
      end, { nargs = "?" })

      -- Interactive attach helper: choose PID or program path
      vim.api.nvim_create_user_command("DapAttach", function()
        local dap = require("dap")
        local choice = vim.fn.inputlist({
          "Attach by:",
          "1. PID",
          "2. Program path",
          "(enter 1 or 2)",
        })
        if choice == 1 then
          local pid = tonumber(vim.fn.input("PID to attach: "))
          if not pid or pid == 0 then
            vim.notify("Invalid PID", vim.log.levels.ERROR)
            return
          end
          dap.run({ name = "Attach (PID)", type = "codelldb", request = "attach", pid = pid, cwd = vim.fn.getcwd() })
        elseif choice == 2 then
          local target = vim.fn.input("Program path: ", vim.fn.getcwd() .. "/", "file")
          if not target or target == "" then
            vim.notify("Invalid program path", vim.log.levels.ERROR)
            return
          end
          dap.run({ name = "Attach (Program)", type = "codelldb", request = "attach", program = target, cwd = vim.fn.getcwd() })
        else
          vim.notify("Cancelled", vim.log.levels.INFO)
        end
      end, {})

      -- Keymaps (local mappings after plugin is loaded)
      local map = vim.keymap.set
  map("n", "<F5>", function() dap.continue() end, { desc = "DAP: Continue" })
  map("n", "<F6>", function() dap.step_into() end, { desc = "DAP: Step Into" })
  map("n", "<F7>", function() dap.step_out() end, { desc = "DAP: Step Out" })
  map("n", "<F8>", function() dap.toggle_breakpoint() end, { desc = "DAP: Toggle Breakpoint" })
    end,
  },
}

