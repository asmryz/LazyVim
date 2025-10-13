local dap = require("dap")
local dapui = require("dapui")

local codelldb_path = vim.fn.stdpath("data") .. "/mason/packages/codelldb/extension/adapter/codelldb"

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
    name = "Launch C Program",
    type = "codelldb",
    request = "launch",
    program = function()
      return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/", "file")
    end,
    cwd = "${workspaceFolder}",
    stopOnEntry = false,
    terminal = "integrated",
  },
}

dap.configurations.cpp = dap.configurations.c

-- 🪄 Auto-close DAP terminal, UI, and REPL after exit
local function close_dap()
  -- best-effort: close REPL and UI
  pcall(function()
    dap.repl.close()
  end)
  pcall(function()
    dapui.close()
  end)

  -- ensure adapter is not left attached: try terminate/disconnect
  pcall(function()
    dap.terminate()
  end)
  pcall(function()
    dap.disconnect()
  end)

  -- close any terminal buffer spawned by DAP or CodeLLDB (broader match)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    if name and name:match("term://.*dap") or (name and name:match("codelldb")) or (name and name:match("lldb")) then
      pcall(function()
        vim.api.nvim_buf_delete(buf, { force = true })
      end)
    end
  end
  -- notify user that cleanup ran (debug-level)
  pcall(function()
    vim.notify("DAP: auto cleanup executed", vim.log.levels.DEBUG)
  end)
end

-- Hook both “terminated” and “exited” events
-- Run cleanup on both terminated and exited events. Use after.* so adapter has sent final events
dap.listeners.after.event_terminated["auto_close"] = function()
  -- small defer to allow final events from adapter
  vim.defer_fn(close_dap, 30)
end
dap.listeners.after.event_exited["auto_close"] = function()
  vim.defer_fn(close_dap, 30)
end
