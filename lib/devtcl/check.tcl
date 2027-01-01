# devtcl::check - lightweight static checks for Tcl source.
#
# The checks are heuristics on lines and commands, not a full parser. Put
# "devtcl:ignore" in a comment on a line to silence findings for that line.

package require Tcl 8.6-
package require devtcl::result

namespace eval ::devtcl::check {
    namespace export check_text check_file find_files
    namespace ensemble create
}

# find_files path
#   Return the .tcl files below a directory, sorted, or the path itself when
#   it is a file. Hidden directories and symlinked directories are skipped.
proc ::devtcl::check::find_files {path} {
    if {[file isfile $path]} {
        return [list $path]
    }
    if {![file isdirectory $path]} {
        return -code error -errorcode [list DEVTCL CHECK PATH $path] \
            "no such file or directory: \"$path\""
    }
    set files [glob -nocomplain -types f -directory $path *.tcl]
    foreach dir [glob -nocomplain -types d -directory $path *] {
        if {[file type $dir] ne "link"
                && ![string match .* [file tail $dir]]} {
            lappend files {*}[find_files $dir]
        }
    }
    return [lsort $files]
}

# check_file path
#   Check one file. Returns a list of {line rule message} findings.
#   Files below a "lib" directory that define procs must provide a package.
proc ::devtcl::check::check_file {path} {
    set library [expr {"lib" in [file split [file dirname \
        [file normalize $path]]] && [file tail $path] ne "pkgIndex.tcl"}]
    return [check_text [::devtcl::result::read_file $path] $library]
}

# check_text text ?library?
#   Check source text. Returns a list of {line rule message} findings in line
#   order. library enables the missing-provide rule.
proc ::devtcl::check::check_text {text {library 0}} {
    set lines [split $text \n]
    set findings [CheckBalance $lines]
    set number 0
    set has_proc 0
    set has_provide 0
    foreach line $lines {
        incr number
        if {[regexp {[ \t]+$} $line]} {
            lappend findings [list $number trailing-whitespace \
                "trailing whitespace"]
        }
        if {[regexp {^\s*#} $line]} {
            continue
        }
        if {[regexp {^\s*proc\s} $line]} {
            set has_proc 1
        }
        if {[regexp {^\s*package\s+provide\s} $line]} {
            set has_provide 1
        }
        # A command starts a line, or follows a bracket, semicolon or brace.
        if {[regexp {(?:^|[\[;\{])\s*expr\s+[^\{\s\\]} $line]} {
            lappend findings [list $number unbraced-expr \
                "brace the expression: expr {...}"]
        }
        if {[regexp {(?:^|[;\{])\s*(if|while)\s+([^\{\s\\]\S*)} \
                $line -> command condition]
                && ![string is boolean -strict $condition]} {
            lappend findings [list $number unbraced-condition \
                "brace the condition: $command {...}"]
        }
        if {[regexp {(?:^|[\[;\{])\s*eval\s} $line]} {
            lappend findings [list $number eval \
                "avoid eval: use {*} to expand arguments"]
        }
    }
    if {$library && $has_proc && !$has_provide} {
        lappend findings [list 1 missing-provide \
            "library file has no \"package provide\""]
    }
    set kept {}
    foreach finding [lsort -integer -index 0 $findings] {
        set line [lindex $lines [lindex $finding 0]-1]
        if {![string match "*#*devtcl:ignore*" $line]} {
            lappend kept $finding
        }
    }
    return $kept
}

# Split the source into top-level commands to find unbalanced delimiters.
proc ::devtcl::check::CheckBalance {lines} {
    set findings {}
    set buffer ""
    set start 1
    set number 0
    foreach line $lines {
        incr number
        if {$buffer eq ""} {
            set start $number
            if {[regexp {^\s*\}} $line]} {
                lappend findings [list $number unbalanced \
                    "unexpected close brace"]
                continue
            }
        }
        append buffer $line \n
        if {[info complete $buffer]} {
            set buffer ""
        }
    }
    if {[string trim $buffer] ne ""} {
        lappend findings [list $start unbalanced \
            "unclosed brace, bracket or quote in the command starting here"]
    }
    return $findings
}

package provide devtcl::check 0.1.0
