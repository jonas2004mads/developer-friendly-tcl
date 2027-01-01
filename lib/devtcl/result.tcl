# devtcl::result - safe file access and readable error formatting.

package require Tcl 8.6-

namespace eval ::devtcl::result {
    namespace export read_file write_file format_error
    namespace ensemble create
}

# read_file path
#   Return the contents of a UTF-8 text file. The channel is always closed.
#   Errors have the errorcode {DEVTCL FILE READ path}.
proc ::devtcl::result::read_file {path} {
    try {
        set chan [open $path r]
        try {
            fconfigure $chan -encoding utf-8
            return [read $chan]
        } finally {
            close $chan
        }
    } on error {message} {
        return -code error -errorcode [list DEVTCL FILE READ $path] \
            "cannot read \"$path\": $message"
    }
}

# write_file path content
#   Write UTF-8 text with LF line endings, creating parent directories.
#   Data goes to a temporary file that is then renamed, so a failed write
#   never leaves a truncated file behind. A symlink at path is replaced.
#   Errors have the errorcode {DEVTCL FILE WRITE path}.
proc ::devtcl::result::write_file {path content} {
    set temp "$path.tmp[pid]"
    try {
        if {[file isdirectory $path]} {
            error "is a directory"
        }
        file mkdir [file dirname $path]
        set chan [open $temp {WRONLY CREAT EXCL}]
        try {
            fconfigure $chan -encoding utf-8 -translation lf
            puts -nonewline $chan $content
        } finally {
            close $chan
        }
        if {[file exists $path] && $::tcl_platform(platform) eq "unix"} {
            file attributes $temp -permissions \
                [file attributes $path -permissions]
        }
        file rename -force -- $temp $path
    } on error {message} {
        catch {file delete -- $temp}
        return -code error -errorcode [list DEVTCL FILE WRITE $path] \
            "cannot write \"$path\": $message"
    }
    return $path
}

# format_error message ?options? ?trace?
#   Format a caught error for people. options is the options dictionary from
#   "catch" or "try". The errorcode is included when it is informative, and
#   the stack trace when trace is true.
proc ::devtcl::result::format_error {message {options {}} {trace 0}} {
    set text "error: $message"
    if {[dict exists $options -errorcode]} {
        set code [dict get $options -errorcode]
        if {$code ni {{} NONE}} {
            append text "\n  code: $code"
        }
    }
    if {$trace && [dict exists $options -errorinfo]} {
        append text "\n  trace:"
        foreach line [split [dict get $options -errorinfo] \n] {
            append text "\n    $line"
        }
    }
    return $text
}

package provide devtcl::result 0.1.0
