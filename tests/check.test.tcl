package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::check

# Return "line rule" pairs for source text.
proc rules {text {library 0}} {
    set result {}
    foreach finding [::devtcl::check::check_text $text $library] {
        lappend result {*}[lrange $finding 0 1]
    }
    return $result
}

test check-1.1 {clean source} -body {
    rules "proc f {x} {\n    if {\$x} {\n        return \[expr {\$x + 1}\]\n    }\n}\n"
} -result {}

test check-1.2 {unclosed brace points at the command start} -body {
    rules "set a 1\nproc f {} \{\n  set b 2\n"
} -result {2 unbalanced}

test check-1.3 {unclosed quote and extra close brace} -body {
    list [rules "puts \"hi\n"] [rules "set a 1\n\}\n"]
} -result {{1 unbalanced} {2 unbalanced}}

test check-1.4 {trailing whitespace} -body {
    rules "set a 1 \nset b 2\n\t\n"
} -result {1 trailing-whitespace 3 trailing-whitespace}

test check-1.5 {footguns} -body {
    # The @ signs keep this file itself free of findings.
    rules [string map {@ ""} [join {
        {set a [@expr $b + 1]}
        {@if $a {puts x}}
        {@eval $cmd}
        {while 1 {break}}
        {namespace eval x {}}
        {# expr $a}
        {puts "the expr command"}
    } \n]]
} -result {1 unbraced-expr 2 unbraced-condition 3 eval}

test check-1.6 {ignore marker} -body {
    rules "eval \$cmd ;# devtcl:ignore"
} -result {}

test check-1.7 {missing provide only matters in libraries} -body {
    set text "proc f {} {}\n"
    list [rules $text] [rules $text 1] [rules "$text\npackage provide f 1" 1]
} -result {{} {1 missing-provide} {}}

cleanupTests
