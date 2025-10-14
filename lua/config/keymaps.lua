-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- ~/.config/nvim/lua/config/keymaps.lua
local dap = require("dap")
local dapui = require("dapui")

vim.keymap.set("n", "<F5>", dap.continue, { desc = "DAP Continue" })
vim.keymap.set("n", "<F7>", dap.step_over, { desc = "DAP Step Over" })
vim.keymap.set("n", "<F6>", dap.step_into, { desc = "DAP Step Into" })
vim.keymap.set("n", "<F12>", dap.step_out, { desc = "DAP Step Out" })
vim.keymap.set("n", "<F8>", dap.toggle_breakpoint, { desc = "DAP Toggle Breakpoint" })
vim.keymap.set("n", "<leader>dr", dap.repl.open, { desc = "DAP Open REPL" })
vim.keymap.set("n", "<leader>du", dapui.toggle, { desc = "DAP UI Toggle" })

-- Helpers: Compile and Run current buffer based on filetype
local function compile_current()
  local ft = vim.bo.filetype
  local file = vim.fn.expand("%:p")
  local out = vim.fn.expand("%:p:r")
  if ft == "c" then
    local cmd = string.format("gcc -g %s -o %s", vim.fn.shellescape(file), vim.fn.shellescape(out))
    vim.notify("Compiling: " .. cmd, vim.log.levels.INFO)
    local res = vim.fn.system(cmd)
    if vim.v.shell_error ~= 0 then
      vim.notify("Compile failed:\n" .. res, vim.log.levels.ERROR)
      return false
    end
    vim.notify("Compile succeeded: " .. out, vim.log.levels.INFO)
    return true
  elseif ft == "cpp" then
    local cmd = string.format("g++ -g %s -o %s", vim.fn.shellescape(file), vim.fn.shellescape(out))
    vim.notify("Compiling: " .. cmd, vim.log.levels.INFO)
    local res = vim.fn.system(cmd)
    if vim.v.shell_error ~= 0 then
      vim.notify("Compile failed:\n" .. res, vim.log.levels.ERROR)
      return false
    end
    vim.notify("Compile succeeded: " .. out, vim.log.levels.INFO)
    return true
  elseif ft == "rust" then
    -- use cargo build if Cargo.toml exists, otherwise rustc on file
    if vim.fn.filereadable("Cargo.toml") == 1 then
      vim.notify("Running: cargo build", vim.log.levels.INFO)
      local res = vim.fn.system("cargo build")
      if vim.v.shell_error ~= 0 then
        vim.notify("Cargo build failed:\n" .. res, vim.log.levels.ERROR)
        return false
      end
      vim.notify("Cargo build succeeded", vim.log.levels.INFO)
      return true
    else
      local cmd = string.format("rustc %s -o %s", vim.fn.shellescape(file), vim.fn.shellescape(out))
      vim.notify("Compiling: " .. cmd, vim.log.levels.INFO)
      local res = vim.fn.system(cmd)
      if vim.v.shell_error ~= 0 then
        vim.notify("Compile failed:\n" .. res, vim.log.levels.ERROR)
        return false
      end
      vim.notify("Compile succeeded: " .. out, vim.log.levels.INFO)
      return true
    end
  else
    vim.notify("No compile step configured for filetype: " .. ft, vim.log.levels.WARN)
    return false
  end
end

local function run_current()
  local ft = vim.bo.filetype
  local file = vim.fn.expand("%:p")
  local out = vim.fn.expand("%:p:r")
  if ft == "c" or ft == "cpp" then
    if vim.fn.filereadable(out) == 1 then
      -- if out is absolute (starts with '/'), don't prefix './'
      local exec = out
      if not exec:match("^/") then
        exec = "./" .. exec
      end
      vim.cmd("term " .. vim.fn.shellescape(exec))
    else
      vim.notify("Executable not found: " .. out .. " (compile first)", vim.log.levels.ERROR)
    end
  elseif ft == "python" then
    vim.cmd("term " .. vim.fn.shellescape("python3 " .. file))
  elseif ft == "javascript" or ft == "typescript" then
    vim.cmd("term " .. vim.fn.shellescape("node " .. file))
  elseif ft == "rust" then
    if vim.fn.filereadable("Cargo.toml") == 1 then
      vim.cmd("term cargo run")
    elseif vim.fn.filereadable(out) == 1 then
      local exec = out
      if not exec:match("^/") then
        exec = "./" .. exec
      end
      vim.cmd("term " .. vim.fn.shellescape(exec))
    else
      vim.notify("No runnable target found; try cargo run or compile first", vim.log.levels.WARN)
    end
  else
    vim.notify("No run step configured for filetype: " .. ft, vim.log.levels.WARN)
  end
end

local function compile_and_run()
  local ok = compile_current()
  if ok then
    -- give filesystem a moment to flush binary
    vim.defer_fn(function()
      run_current()
    end, 100)
  end
end

-- Mappings: <leader>cc (Compile), <leader>rc (Run), <leader>cr (Compile & Run)
vim.keymap.set("n", "<leader>cc", compile_current, { desc = "Compile Code" })
vim.keymap.set("n", "<leader>cr", run_current, { desc = "Run Code" })
vim.keymap.set("n", "<leader>cx", compile_and_run, { desc = "Compile & Run Code" })

local map = vim.keymap.set
local opts = { noremap = true, silent = true }

-- Switch buffers with Tab and Shift-Tab
map("n", "<Tab>", "<cmd>bnext<cr>", opts)
map("n", "<S-Tab>", "<cmd>bprevious<cr>", opts)
