# Third-party tools, installed by install.sh with `brew bundle`.
#
# A formula is skipped when its command is already available, whatever
# installed it (cargo, apt, manual install...). Packages without a command
# (e.g. zsh plugins) are listed unconditionally: Homebrew skips them if it
# installed them already.
#
# OS specific packages go in `if OS.mac?` / `if OS.linux?` blocks.

# Returns true if `command` is not found in the user's PATH. brew evaluates the
# Brewfile with a minimal PATH (/usr/bin:/bin...): the user's PATH is in HOMEBREW_PATH.
def missing?(command)
  ENV.fetch("HOMEBREW_PATH", ENV["PATH"]).split(":").none? do |dir|
    File.executable?(File.join(dir, command))
  end
end

brew "bat"              if missing?("bat")
brew "dust"             if missing?("dust")
brew "eza"              if missing?("eza")
brew "fd"               if missing?("fd")
brew "fzf"              if missing?("fzf")
brew "git-delta"        if missing?("delta")
brew "lazygit"          if missing?("lazygit")
brew "neovim"           if missing?("nvim")
brew "node"             if missing?("node")         # needed by some LSP servers (e.g. yamlls)
brew "ripgrep"          if missing?("rg")
brew "starship"         if missing?("starship")
brew "stow"             if missing?("stow")         # links the dotfiles (see install.sh)
brew "tmux"             if missing?("tmux")
brew "tree-sitter-cli"  if missing?("tree-sitter")  # builds nvim-treesitter parsers
brew "zoxide"           if missing?("zoxide")
brew "zsh-syntax-highlighting"
