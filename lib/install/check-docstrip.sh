#!/usr/bin/env bash
set -euo pipefail

source_root=$(realpath "$(dirname "${BASH_SOURCE[0]}")/../..")
# Set this to a new directory to retain generated files and failed controls.
if [[ -n ${COCOTEX_TEST_OUTPUT:-} ]]; then
    mkdir "$COCOTEX_TEST_OUTPUT"
    scratch=$(realpath "$COCOTEX_TEST_OUTPUT")
else
    scratch=$(mktemp -d)
fi

# TeX output goes to files, so show the end of the newest log when a run fails.
finish() {
    local status=$?
    local log
    if [[ $status != 0 ]]; then
        log=$(ls -t "$scratch"/build-one/*.log 2>/dev/null | head -n 1) || true
        if [[ -n $log ]]; then
            echo "Check failed. End of the newest TeX log, ${log##*/}:" >&2
            tail -n 60 "$log" >&2
        fi
    fi
    if [[ -z ${COCOTEX_TEST_OUTPUT:-} ]]; then rm -rf "$scratch"; fi
    exit "$status"
}
trap finish EXIT

cp -R "$source_root/build.sh" "$source_root/VERSION" "$source_root/src" "$scratch/"
mkdir -p "$scratch/lib/ruby"
cp -R "$source_root/lib/install" "$scratch/lib/"
cp "$source_root/lib/ruby/Gemfile" "$source_root"/lib/ruby/*.rb "$scratch/lib/ruby/"

(
    cd "$scratch"
    touch source.sh
    export BUNDLE_PATH=${BUNDLE_PATH:-$scratch/gems}
    export BUNDLE_APP_CONFIG="$scratch/bundle-config"
    # Bootstrap once; build.sh itself keeps its normal frozen build path.
    bundle_args=()
    if [[ ${COCOTEX_BUNDLE_LOCAL:-0} == 1 ]]; then bundle_args+=(--local); fi
    (cd lib/ruby && BUNDLE_FROZEN=false bundle install "${bundle_args[@]}")
    for run in one two; do
        ./build.sh build --keep-temp --no-color --out "build-$run" --temp-dir "$scratch/temp-$run"
        (
            cd "build-$run"
            sha256sum --check "$source_root/lib/install/generated.sha256"
            find . -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort > "$scratch/outputs-$run"
        )
    done
    awk '{print $2}' "$source_root/lib/install/generated.sha256" | LC_ALL=C sort > expected
    cmp expected outputs-one
    cmp expected outputs-two
    cmp temp-one/cocotex.dtx temp-two/cocotex.dtx
    while read -r output; do
        cmp "build-one/$output" "build-two/$output"
        test "$(stat -c %a "build-one/$output")" = "$(stat -c %a "build-two/$output")"
    done < expected
    # The behavioral test loads these generated packages, never installed substitutes.
    cp "$source_root/lib/install/float-regression.tex" "$source_root/lib/install/notes-regression.tex" \
        "$source_root/lib/install/heading-endnotes-regression.tex" \
        "$source_root/lib/install/table-endnotes-regression.tex" \
        "$source_root/lib/install/table-footnotes-hyperref-regression.tex" \
        "$source_root/lib/install/table-footnotes-plain-regression.tex" \
        "$source_root/externals/htmltabs/htmltabs.sty" build-one/
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode float-regression.tex > float-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode float-regression.tex > float-pass2.stdout)
    python3 "$source_root/lib/install/check-floats.py" "$scratch/build-one"
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode notes-regression.tex > notes-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode notes-regression.tex > notes-pass2.stdout)

    check_table_footnotes_run() {
        local job=$1
        local expect_hyperref=$2
        local dir="$scratch/build-one"
        if grep -Eq 'destination with the same identifier|ignoring duplicate destination|undefined references|Missing number' "$dir/$job.log"; then
            echo "Table footnote check failed on $job.log warnings" >&2
            grep -E 'destination with the same identifier|ignoring duplicate destination|undefined references|Missing number' "$dir/$job.log" >&2
            return 1
        fi
        awk -v expect_hyperref="$expect_hyperref" '
            function nth_group(s, want,    i, c, depth, idx, start) {
                depth = 0; idx = 0; start = 0
                for (i = 1; i <= length(s); i++) {
                    c = substr(s, i, 1)
                    if (c == "{") {
                        if (depth == 0) start = i + 1
                        depth++
                    } else if (c == "}") {
                        depth--
                        if (depth == 0) {
                            idx++
                            if (idx == want) return substr(s, start, i - start)
                        }
                    }
                }
                return ""
            }
            BEGIN {
                exact["fn:body-pre"] = "1"
                exact["fn:dec-auto"] = "2"
                exact["fn:dec-opt"] = "9"
                exact["fn:dec-mix-a"] = "a"
                exact["fn:dec-next"] = "3"
                exact["fn:alpha-low"] = "a"
                exact["fn:alpha-low-opt"] = "a"
                exact["fn:alpha-up"] = "A"
                exact["fn:alpha-up-opt"] = "A"
                exact["fn:roman-low"] = "i"
                exact["fn:xftn-i"] = "i"
                exact["fn:cell-a"] = "a"
                exact["fn:cell-b"] = "b"
                exact["fn:rep-1"] = "a"
                exact["fn:rep-2"] = "a"
                exact["fn:mp-early"] = "a"
                exact["fn:mp-late"] = "a"
                exact["fn:mp-late-b"] = "b"
                exact["fn:body-post"] = "4"
                substr_expect["fn:sym-star"] = "textasteriskcentered"
                substr_expect["fn:sym-dag"] = "textdagger"
                substr_expect["fn:sym-opt"] = "textdagger"
                all_count = 0
                for (k in exact) { required[k] = 1; all_count++ }
                for (k in substr_expect) { required[k] = 1; all_count++ }
                unlinked["fn:xftn-i"] = 1
            }
            substr($0, 1, 10) == "\\newlabel{" {
                name = nth_group($0, 1)
                fields = nth_group($0, 2)
                mark[name] = nth_group(fields, 1)
                page[name] = nth_group(fields, 2)
                href[name] = nth_group(fields, 4)
            }
            END {
                checked = 0
                linked = 0
                for (k in required) {
                    if (!(k in mark)) {
                        printf("missing label %s\n", k) > "/dev/stderr"
                        exit 1
                    }
                    if (k in exact && mark[k] != exact[k]) {
                        printf("label %s mark=%s expected=%s\n", k, mark[k], exact[k]) > "/dev/stderr"
                        exit 1
                    }
                    if (k in substr_expect && index(mark[k], substr_expect[k]) == 0) {
                        printf("label %s mark=%s missing=%s\n", k, mark[k], substr_expect[k]) > "/dev/stderr"
                        exit 1
                    }
                    if (page[k] !~ /^[0-9]+$/ || (page[k] + 0) < 1) {
                        printf("label %s invalid page=%s\n", k, page[k]) > "/dev/stderr"
                        exit 1
                    }
                    checked++
                    if (expect_hyperref == 1 && !(k in unlinked)) {
                        if (href[k] !~ /^Hfootnote\.[0-9]+$/) {
                            printf("label %s invalid href=%s\n", k, href[k]) > "/dev/stderr"
                            exit 1
                        }
                        if (href[k] in seen_href) {
                            printf("duplicate href %s for %s and %s\n", href[k], seen_href[href[k]], k) > "/dev/stderr"
                            exit 1
                        }
                        seen_href[href[k]] = k
                        linked++
                        print href[k]
                    }
                }
                if (checked != all_count) {
                    printf("checked=%d expected=%d\n", checked, all_count) > "/dev/stderr"
                    exit 1
                }
                if ((page["fn:mp-late"] + 0) <= (page["fn:mp-early"] + 0)) {
                    printf("multipage table did not break: early=%s late=%s\n", page["fn:mp-early"], page["fn:mp-late"]) > "/dev/stderr"
                    exit 1
                }
                if ((page["fn:mp-late-b"] + 0) != (page["fn:mp-late"] + 0)) {
                    printf("late cell notes split pages: late=%s late-b=%s\n", page["fn:mp-late"], page["fn:mp-late-b"]) > "/dev/stderr"
                    exit 1
                }
                if (expect_hyperref == 1 && linked != (all_count - 1)) {
                    printf("linked=%d expected=%d\n", linked, all_count - 1) > "/dev/stderr"
                    exit 1
                }
            }
        ' "$dir/$job.aux" > "$dir/$job.hrefs"
        if [[ $expect_hyperref == 1 ]]; then
            while IFS= read -r target; do
                LC_ALL=C grep -aFq "/D ($target)" "$dir/$job.pdf"
                LC_ALL=C grep -aEq "\(${target//./\\.}\) [0-9]+ 0 R" "$dir/$job.pdf"
            done < "$dir/$job.hrefs"
        fi
    }

    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode table-footnotes-hyperref-regression.tex > table-footnotes-hyperref-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode table-footnotes-hyperref-regression.tex > table-footnotes-hyperref-pass2.stdout)
    check_table_footnotes_run table-footnotes-hyperref-regression 1

    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -jobname=table-footnotes-hyperref-before '\def\loadhyperrefbefore{1}\input{table-footnotes-hyperref-regression.tex}' > table-footnotes-hyperref-before-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -jobname=table-footnotes-hyperref-before '\def\loadhyperrefbefore{1}\input{table-footnotes-hyperref-regression.tex}' > table-footnotes-hyperref-before-pass2.stdout)
    check_table_footnotes_run table-footnotes-hyperref-before 1

    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode table-footnotes-plain-regression.tex > table-footnotes-plain-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode table-footnotes-plain-regression.tex > table-footnotes-plain-pass2.stdout)
    check_table_footnotes_run table-footnotes-plain-regression 0

    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -jobname=table-footnotes-plain-htmltabs-first '\def\loadhtmltabsbefore{1}\input{table-footnotes-plain-regression.tex}' > table-footnotes-plain-htmltabs-first-pass1.stdout)
    (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -jobname=table-footnotes-plain-htmltabs-first '\def\loadhtmltabsbefore{1}\input{table-footnotes-plain-regression.tex}' > table-footnotes-plain-htmltabs-first-pass2.stdout)
    check_table_footnotes_run table-footnotes-plain-htmltabs-first 0

    check_table_endnotes_run() {
        local job=$1
        local links=$2
        local dir="$scratch/build-one"
        local problems='destination with the same identifier|multiply.defined|undefined references'
        if grep -E "$problems" "$dir/$job.log" >&2; then
            echo "Table endnote check failed on $job.log warnings" >&2
            return 1
        fi
        # Each endnote is written once, in reading order. A repeated header adds none.
        awk '
            sub(/.*\\@doanenote/, "") { number = $0; gsub(/[^0-9]/, "", number) }
            match($0, /[A-Z][A-Z][A-Z]+$/) { print number, substr($0, RSTART) }
        ' "$dir/$job.ent" > "$dir/$job.endnotes"
        printf '%s\n' PRE ONE TWOA TWOB MIXA MIXB REP AUTOA AUTOB AUTOC AUTOD NESTOUT NESTA NESTB \
            ROTATED SPLIT HEAD EARLY LATE POST | awk '{print NR, $1}' > "$dir/$job.endnotes-expected"
        diff "$dir/$job.endnotes-expected" "$dir/$job.endnotes" >&2
        # Every trial of a cell shows the numbers of its final rendering.
        awk -F: '
            $1 == "ENMARK" && $2 == "trial" { trial[$3] = trial[$3] " " $4 }
            $1 == "ENMARK" && $2 == "final" { final[$3] = final[$3] " " $4 }
            END {
                for (cell in final) {
                    cells++
                    rest = trial[cell]
                    while (rest != "" && index(rest " ", final[cell] " ") == 1)
                        rest = substr(rest, length(final[cell]) + 1)
                    if (trial[cell] == "" || rest != "") {
                        printf("cell %s trial=%s final=%s\n", cell, trial[cell], final[cell]) > "/dev/stderr"
                        failed = 1
                    }
                }
                exit (failed || cells < 13)
            }
        ' "$dir/$job.log"
        awk -v links="$links" '
            /^\\newlabel\{(en|fn|row):/ {
                split($0, part, /[{}]+/)
                mark[part[2]] = part[3]
                page[part[2]] = part[4]
            }
            /^\\newlabel\{endnote-[0-9]+\}/ { marks++ }
            /^\\newlabel\{endnotetext-[0-9]+\}/ { texts++ }
            END {
                count = split("pre one two-a two-b mix-a mix-b rep auto-a auto-b auto-c auto-d " \
                    "nest-out nest-a nest-b rot split head early late post", name, " ")
                for (i = 1; i <= count; i++)
                    if (mark["en:" name[i]] != i) {
                        printf("label en:%s mark=%s expected=%d\n", name[i], mark["en:" name[i]], i) > "/dev/stderr"
                        failed = 1
                    }
                if (mark["fn:mix"] != "1") { print "footnote mark changed" > "/dev/stderr"; failed = 1 }
                if (page["row:late"] + 0 <= page["row:early"] + 0) { print "table did not break" > "/dev/stderr"; failed = 1 }
                if (links == 1 && (marks != count || texts != count)) {
                    printf("endnote links: marks=%d texts=%d\n", marks, texts) > "/dev/stderr"
                    failed = 1
                }
                exit failed
            }
        ' "$dir/$job.aux"
    }

    run_table_endnotes() {
        local job=$1
        local links=$2
        local definitions=$3
        local pass
        for pass in 1 2 3; do
            (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -jobname="$job" "$definitions\\input{table-endnotes-regression.tex}" > "$job-pass$pass.stdout")
        done
        check_table_endnotes_run "$job" "$links"
    }
    run_table_endnotes table-endnotes-plain 0 ''
    run_table_endnotes table-endnotes-hyperref 0 '\def\withhyperref{1}'
    run_table_endnotes table-endnotes-links 1 '\def\withhyperref{1}\def\withendnotelinks{1}'

    check_heading_endnotes_run() {
        local job=$1
        local dir="$scratch/build-one"
        if grep -E 'multiply.defined|undefined references' "$dir/$job.log" >&2; then
            echo "Heading endnote check failed on $job.log warnings" >&2
            return 1
        fi
        # Each endnote is written once, in reading order. SUBTITLE has an explicit number.
        awk '
            sub(/.*\\@doanenote/, "") { number = $0; gsub(/[^0-9]/, "", number) }
            match($0, /[A-Z][A-Z][A-Z]+$/) { print number, substr($0, RSTART) }
        ' "$dir/$job.ent" > "$dir/$job.endnotes"
        printf '%s\n' '1 PRE' '2 HEAD' '8 SUBTITLE' '3 SPLIT' '4 TOP' '5 TWO' '6 LIST' '7 BOTTOM' \
            '8 MAIN' '9 CHILD' '10 TABLE' '11 POST' > "$dir/$job.endnotes-expected"
        diff "$dir/$job.endnotes-expected" "$dir/$job.endnotes" >&2
        # Contents lists and running titles keep the text and drop the notes.
        cat "$dir/$job.toc" "$dir/$job.lof" "$dir/$job.lot" > "$dir/$job.lists"
        grep -E '^(RUNNING|BOOK):' "$dir/$job.log" >> "$dir/$job.lists"
        if grep -E 'note|label|UNPRINTED' "$dir/$job.lists" >&2; then
            echo "Endnotes left in the lists or running titles of $job" >&2
            return 1
        fi
        local text
        for text in 'TocTitle.*PLAINHEAD' 'TocSubtitle.*SUBHEAD' 'TocTitle.*MARKHEAD' 'ListofCaption.*TOPCAP two' \
            'ListofCaption.*OVERRIDE' 'ListofCaption.*BOTTOMCAP' 'ListofCaption.*MAINCAP' 'ListofCaption.*SUBCAP' \
            'ListofCaption.*TABLECAP' '^RUNNING:PLAINHEAD$' '^RUNNING:MARKHEAD' '^BOOK:BOOKTITLE:BOOKTITLE$'; do
            grep -Eq -- "$text" "$dir/$job.lists" || { echo "$job lacks $text" >&2; return 1; }
        done
        # Captions are measured with the numbers that they print.
        sed -n 's/^ENMARK:trial://p' "$dir/$job.log" | sort -nu | paste -sd' ' > "$dir/$job.trials"
        echo '4 5 6 7 8 9 10' | diff - "$dir/$job.trials" >&2
        awk '
            /^\\newlabel\{(en|fig|tab):/ { split($0, part, /[{}]+/); mark[part[2]] = part[3] }
            END {
                count = split("en:pre=1 en:head=2 en:sub=8 en:split=3 en:top=4 en:two=5 en:list=6 en:bottom=7 " \
                    "en:main=8 en:child=9 en:table=10 en:post=11 fig:top=1 fig:list=2 fig:bottom=3 fig:sub=4 tab:top=1", want, " ")
                for (i = 1; i <= count; i++) {
                    split(want[i], pair, "=")
                    if (mark[pair[1]] != pair[2]) {
                        printf("label %s mark=%s expected=%s\n", pair[1], mark[pair[1]], pair[2]) > "/dev/stderr"
                        failed = 1
                    }
                }
                exit failed
            }
        ' "$dir/$job.aux"
    }

    run_heading_endnotes() {
        local job=$1
        local definitions=$2
        local pass
        for pass in 1 2 3; do
            (cd build-one && pdflatex -no-shell-escape -halt-on-error -interaction=nonstopmode -jobname="$job" "$definitions\\input{heading-endnotes-regression.tex}" > "$job-pass$pass.stdout")
        done
        check_heading_endnotes_run "$job"
    }
    run_heading_endnotes heading-endnotes-dualnotes ''
    run_heading_endnotes heading-endnotes-endnotes '\def\withendnotes{1}'
)
