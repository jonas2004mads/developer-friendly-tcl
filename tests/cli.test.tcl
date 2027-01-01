package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::cli

set simple {
    name tool
    description "A tool."
    options {
        {name verbose short v help "More output"}
        {name quiet short q}
        {name port short p type value default 80 help "Port"}
    }
    positionals {{name file help "Input"} {name rest required 0 variadic 1}}
}
set multi {
    name app
    options {{name verbose short v}}
    commands {
        serve {
            description "Start"
            options {{name port type value default 1}}
        }
        add {positionals {{name item}}}
    }
}

proc parse {spec args} {
    return [::devtcl::cli::parse $spec $args]
}
proc opt {name spec args} {
    return [dict get [::devtcl::cli::parse $spec $args] options $name]
}

test cli-1.1 {defaults} -body {
    parse $simple f
} -result {command {} options {verbose 0 quiet 0 port 80} args f help 0}

test cli-1.2 {value flag forms} -body {
    list [opt port $simple f --port 1] [opt port $simple f --port=2] \
        [opt port $simple f -p 3] [opt port $simple f -p4] \
        [opt port $simple f --port=] [opt port $simple f --port=a=b]
} -result {1 2 3 4 {} a=b}

test cli-1.3 {grouped short options} -body {
    dict get [parse $simple -vqp 9 f] options
} -result {verbose 1 quiet 1 port 9}

test cli-1.4 {boolean flag with a value} -body {
    list [opt verbose $simple f --verbose=no] \
        [opt verbose $simple f --verbose=true]
} -result {0 1}

test cli-1.5 {double dash, single dash and negative numbers} -body {
    dict get [parse $simple - -5 -- -v --port] args
} -result {- -5 -v --port}

test cli-1.6 {value may start with a dash} -body {
    opt port $simple f --port -5
} -result -5

test cli-2.1 {subcommand with options on either side} -body {
    parse $multi -v serve --port 5
} -result {command serve options {verbose 1 port 5} args {} help 0}

test cli-2.2 {program options after the subcommand} -body {
    dict get [parse $multi add x -v] options
} -result {verbose 1}

test cli-2.3 {no subcommand} -body {
    dict get [parse $multi] command
} -result {}

foreach {id spec arguments expected} [list \
    1 $simple {f --nope} {unknown option "--nope"} \
    2 $simple {f -x} {unknown option "-x"} \
    3 $simple {f --port} {option "--port" needs a value} \
    4 $simple {f -p} {option "-p" needs a value} \
    5 $simple {} {missing argument <file>} \
    6 $simple {f --verbose=x} {option "--verbose" expects a boolean, got "x"} \
    7 $multi {nope} {unknown command "nope"} \
    8 $multi {add a b} {unexpected argument "b"} \
    9 $multi {--port 5 serve} {unknown option "--port"} \
] {
    test cli-3.$id "usage error: $expected" -body {
        catch {::devtcl::cli::parse $spec $arguments} message options
        list [dict get $options -errorcode] $message
    } -result [list {DEVTCL CLI USAGE} $expected]
}

test cli-4.1 {help flag skips required arguments} -body {
    list [dict get [parse $simple --help] help] \
        [dict get [parse $multi add -h] help] \
        [dict get [parse $multi add -h] command]
} -result {1 1 add}

test cli-4.2 {help text} -body {
    ::devtcl::cli::help $simple
} -result {Usage: tool [options] <file> [rest...]

A tool.

Arguments:
  file  Input
  rest

Options:
  -v, --verbose       More output
  -q, --quiet
  -p, --port <value>  Port (default: 80)
  -h, --help          Show this help}

test cli-4.3 {help lists commands and covers subcommands} -body {
    list [string match "*Usage: app*<command>*Commands:*serve  Start*" \
            [::devtcl::cli::help $multi]] \
        [string match "Usage: app serve*--port*--verbose*" \
            [::devtcl::cli::help $multi serve]]
} -result {1 1}

cleanupTests
