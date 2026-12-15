-- Inline images outside tmux only. Snacks' terminal probe workaround checks
-- extended-keys=on but misses =always, leaking terminal replies into picker
-- input and potentially freezing Markdown previews (snacks.nvim#2332).
-- Keep tmux extended keys for pi; avoid the image probe instead.
return {
  {
    "folke/snacks.nvim",
    opts = {
      image = { enabled = not vim.env.TMUX },
    },
  },
}
