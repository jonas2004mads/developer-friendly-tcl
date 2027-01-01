# devtcl::cli - declarative argument parser with generated help.
#
# A spec is a dictionary. Only "name" is required:
#   name         program name
#   description  one-line summary
#   options      list of dictionaries: name, short, type (flag|value),
#                default, help
#   positionals  list of dictionaries: name, required (default 1),
#                variadic (default 0), help
#   commands     dictionary of subcommand name -> spec without "name"

package require Tcl 8.6-

namespace eval ::devtcl::cli {
    namespace export parse help
    namespace ensemble create
}

# parse spec argv
#   Parse arguments into a dictionary with the keys:
#     command  chosen subcommand, or ""
#     options  dictionary of every option by long name, defaults included
#     args     list of positional arguments
#     help     1 when -h or --help was given
#   Options of the program also work after the subcommand. Bad input is an
#   error with the errorcode {DEVTCL CLI USAGE}.
proc ::devtcl::cli::parse {spec argv} {
    set result [dict create command "" options {} args {} help 0]
    set known {}
    set shorts {}
    Register [Get $spec options] known shorts result
    set commands [Get $spec commands]
    set active $spec
    set positional {}
    set only_positional 0

    for {set i 0} {$i < [llength $argv]} {incr i} {
        set arg [lindex $argv $i]
        if {$only_positional || $arg eq "-" || ![string match -* $arg]
                || ([regexp {^-[0-9.]} $arg]
                    && ![dict exists $shorts [string index $arg 1]])} {
            if {$commands ne "" && [dict get $result command] eq ""} {
                if {![dict exists $commands $arg]} {
                    Fail "unknown command \"$arg\""
                }
                dict set result command $arg
                set active [dict get $commands $arg]
                Register [Get $active options] known shorts result
            } else {
                lappend positional $arg
            }
            continue
        }
        if {$arg eq "--"} {
            set only_positional 1
            continue
        }
        if {[string match --* $arg]} {
            set name [string range $arg 2 end]
            set has_value [regexp {^([^=]*)=(.*)$} $name -> name value]
            if {$name eq "help" && ![dict exists $known help]} {
                dict set result help 1
                return $result
            }
            if {![dict exists $known $name]} {
                Fail "unknown option \"--$name\""
            }
            if {[dict get $known $name] eq "flag"} {
                if {!$has_value} {
                    set value 1
                } elseif {![string is boolean -strict $value]} {
                    Fail "option \"--$name\" expects a boolean, got \"$value\""
                }
                dict set result options $name [expr {bool($value)}]
                continue
            }
            if {!$has_value} {
                if {[incr i] >= [llength $argv]} {
                    Fail "option \"--$name\" needs a value"
                }
                set value [lindex $argv $i]
            }
            dict set result options $name $value
            continue
        }
        # Short options: -v, grouped -vq, -p 80 and -p80.
        for {set j 1} {$j < [string length $arg]} {incr j} {
            set short [string index $arg $j]
            if {![dict exists $shorts $short]} {
                if {$short eq "h"} {
                    dict set result help 1
                    return $result
                }
                Fail "unknown option \"-$short\""
            }
            set name [dict get $shorts $short]
            if {[dict get $known $name] eq "flag"} {
                dict set result options $name 1
                continue
            }
            set value [string range $arg $j+1 end]
            if {$value eq ""} {
                if {[incr i] >= [llength $argv]} {
                    Fail "option \"-$short\" needs a value"
                }
                set value [lindex $argv $i]
            }
            dict set result options $name $value
            break
        }
    }
    if {$commands eq "" || [dict get $result command] ne ""} {
        CheckPositionals [Get $active positionals] $positional
    }
    dict set result args $positional
    return $result
}

# help spec ?command?
#   Return help text for the program, or for one of its subcommands.
proc ::devtcl::cli::help {spec {command ""}} {
    set usage "Usage: [dict get $spec name]"
    set options [Get $spec options]
    set commands {}
    if {$command eq ""} {
        set active $spec
        set commands [Get $spec commands]
    } else {
        if {![dict exists $spec commands $command]} {
            Fail "unknown command \"$command\""
        }
        set active [dict get $spec commands $command]
        append usage " $command"
        set options [concat [Get $active options] $options]
    }
    append usage { [options]}
    if {$commands ne ""} {
        append usage " <command>"
    }

    set positional_rows {}
    foreach positional [Get $active positionals] {
        set name [dict get $positional name]
        lappend positional_rows $name [Get $positional help]
        if {[Get $positional variadic 0]} {
            append name ...
        }
        if {[Get $positional required 1]} {
            append usage " <$name>"
        } else {
            append usage " \[$name\]"
        }
    }
    set command_rows {}
    dict for {name sub} $commands {
        lappend command_rows $name [Get $sub description]
    }
    set option_rows {}
    foreach option $options {
        set label "    "
        if {[dict exists $option short]} {
            set label "-[dict get $option short], "
        }
        append label "--[dict get $option name]"
        set text [Get $option help]
        if {[Get $option type flag] eq "value"} {
            append label " <value>"
            if {[Get $option default] ne ""} {
                append text " (default: [dict get $option default])"
            }
        }
        lappend option_rows $label [string trim $text]
    }
    lappend option_rows "-h, --help" "Show this help"

    set text $usage
    if {[Get $active description] ne ""} {
        append text "\n\n[dict get $active description]"
    }
    append text [Section Commands $command_rows]
    append text [Section Arguments $positional_rows]
    append text [Section Options $option_rows]
    return $text
}

proc ::devtcl::cli::Section {title rows} {
    if {[llength $rows] == 0} {
        return ""
    }
    set width 0
    foreach {label text} $rows {
        set width [expr {max($width, [string length $label])}]
    }
    set section "\n\n$title:"
    foreach {label text} $rows {
        append section "\n" \
            [string trimright [format "  %-*s  %s" $width $label $text]]
    }
    return $section
}

proc ::devtcl::cli::Get {dictionary key {default ""}} {
    if {[dict exists $dictionary $key]} {
        return [dict get $dictionary $key]
    }
    return $default
}

# Add option definitions to the lookup tables and store their defaults.
proc ::devtcl::cli::Register {options knownVar shortsVar resultVar} {
    upvar 1 $knownVar known $shortsVar shorts $resultVar result
    foreach option $options {
        set name [dict get $option name]
        set type [Get $option type flag]
        if {$type ni {flag value}} {
            return -code error "bad type \"$type\" for option \"$name\":\
                must be flag or value"
        }
        dict set known $name $type
        if {[dict exists $option short]} {
            dict set shorts [dict get $option short] $name
        }
        set fallback [expr {$type eq "flag" ? 0 : ""}]
        dict set result options $name [Get $option default $fallback]
    }
}

proc ::devtcl::cli::CheckPositionals {definitions values} {
    set index 0
    foreach definition $definitions {
        if {$index >= [llength $values] && [Get $definition required 1]} {
            Fail "missing argument <[dict get $definition name]>"
        }
        if {[Get $definition variadic 0]} {
            return
        }
        incr index
    }
    if {[llength $values] > $index} {
        Fail "unexpected argument \"[lindex $values $index]\""
    }
}

proc ::devtcl::cli::Fail {message} {
    return -level 2 -code error -errorcode {DEVTCL CLI USAGE} $message
}

package provide devtcl::cli 0.1.0
