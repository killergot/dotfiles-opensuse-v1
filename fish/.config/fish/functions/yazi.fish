function yazi --description 'Browse files, then open the choice after Yazi exits'
    set -l chooser_file (mktemp -t yazi-chooser.XXXXXXXX)
    or return 1

    command yazi $argv --chooser-file="$chooser_file"
    set -l yazi_status $status

    if test $yazi_status -ne 0
        rm -f -- "$chooser_file"
        return $yazi_status
    end

    set -l edit_files
    while read -l selected_file
        set -l mime_type (file -L --brief --mime-type -- "$selected_file" 2>/dev/null)

        if string match -q 'text/*' -- "$mime_type"; or test "$mime_type" = application/json; or string match -rqi '\.(toml|lua|md|json|yml|yaml|ini|conf|sh|fish|zsh|bash|py|js|ts|tsx|jsx|rs|go|c|cpp|h|hpp|css|html|xml|sql|env)$' -- "$selected_file"
            set -a edit_files "$selected_file"
        else
            xdg-open "$selected_file" >/dev/null 2>&1 &
        end
    end < "$chooser_file"

    rm -f -- "$chooser_file"

    if test (count $edit_files) -gt 0
        command nvim -- $edit_files
        return $status
    end
end
