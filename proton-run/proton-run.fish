function proton-run --description 'Run a Windows .exe through umu + Proton'
    argparse -s 'p/prefix=' 'P/proton=' 'e/env=+' 'n/dry-run' 'h/help' -- $argv
    or return 1

    if set -q _flag_help; or test (count $argv) -eq 0
        echo "Usage: proton-run [-p PREFIX_DIR] [-P PROTON_DIR] [-e KEY=VALUE]... [-n] /path/program.exe [program args...]"
        echo "  -p  Wine prefix folder (default: ~/.local/share/umu-prefixes/default)"
        echo "  -P  Proton folder (default: newest GE-Proton in ~/.local/share/Steam/compatibilitytools.d)"
        echo "  -e  extra environment variable for the program (repeatable), e.g. -e MYVAR=value"
        echo "      Windows programs read paths in Windows form: Linux /home/me/x is Z:\\home\\me\\x"
        echo "  -n  only print the command, do not run"
        return 0
    end

    set -l exe (realpath -- $argv[1] 2>/dev/null)
    if test -z "$exe"; or not test -f "$exe"
        echo "proton-run: file not found: $argv[1]" >&2
        return 1
    end
    set -e argv[1]

    set -l prefix ~/.local/share/umu-prefixes/default
    set -q _flag_prefix; and set prefix (realpath -m -- $_flag_prefix)

    set -l proton
    if set -q _flag_proton
        set proton (realpath -- $_flag_proton)
    else
        set proton (string join \n ~/.local/share/Steam/compatibilitytools.d/GE-Proton* | sort -V | tail -1)
    end
    if test -z "$proton"; or not test -x "$proton/proton"
        echo "proton-run: no usable Proton folder (got: '$proton'). Use -P." >&2
        return 1
    end

    set -l dir (dirname -- $exe)
    set -l cmd env -C $dir PROTONPATH=$proton WINEPREFIX=$prefix GAMEID=umu-0 $_flag_env umu-run $exe $argv

    if set -q _flag_dry_run
        echo (string escape -- $cmd)
        return 0
    end
    mkdir -p -- $prefix
    $cmd
end
