function rub_terminal_tools_help --description 'Show local terminal tools help'
    printf '\n'
    printf '%s\n' 'Local terminal tools'
    printf '%s\n' --------------------
    printf '%s\n' Git
    printf '%s\n' '  git status -sb'
    printf '%s\n' '  git diff'
    printf '%s\n' '  git diff --staged'
    printf '%s\n' '  git log --oneline --graph --decorate -20'
    printf '%s\n' '  git switch -c <branch>'
    printf '%s\n' '  git add -p'
    printf '%s\n' '  git commit'
    printf '%s\n' '  git pull --rebase'
    printf '%s\n' '  git push'
    printf '%s\n' ''
    printf '%s\n' VPN
    printf '%s\n' '  vpn status'
    printf '%s\n' '  vpn up / vpn down / vpn restart'
    printf '%s\n' '  vpn ip'
    printf '%s\n' '  vpn demo up / vpn demo down / vpn demo status'
    printf '%s\n' '  happ'
    printf '%s\n' '  AmneziaVPN'
    printf '%s\n' ''
    printf '%s\n' Yazi
    printf '%s\n' '  y            open yazi and cd to selected directory'
    printf '%s\n' '  gh/gc/gn/gD  yazi jumps: home/config/nvim/dotfiles'
    printf '%s\n' '  gf           yazi flat view'
    printf '%s\n' '  gr           yazi cd to git root'
    printf '%s\n' '  yp           copy selected paths'
    printf '%s\n' ''
    printf '%s\n' 'Neovim profiles'
    printf '%s\n' '  nvim'
    printf '%s\n' '  lazyvim      NVIM_APPNAME=nvim-lazyvim nvim'
    printf '%s\n' '  env NVIM_APPNAME=nvim-kickstart nvim'
    printf '%s\n' '  env NVIM_APPNAME=nvim-normal nvim'
    printf '%s\n' ''
    printf '%s\n' Dotfiles
    printf '%s\n' '  cd ~/dotfiles'
    printf '%s\n' '  ./scripts/install.sh fish'
    printf '%s\n' '  ./scripts/install.sh nvim waybar niri kitty yazi'
    printf '\n'

    if status is-interactive
        commandline -f repaint
    end

    return 0
end
