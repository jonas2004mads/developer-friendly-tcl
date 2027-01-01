package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::result

test result-1.1 {round trip with unicode and new directories} -setup {
    set dir [makeDirectory result]
} -body {
    set path [file join $dir a b file.txt]
    ::devtcl::result::write_file $path "first"
    ::devtcl::result::write_file $path "\u00e9\u20ac\nline"
    list [expr {[::devtcl::result::read_file $path] eq "\u00e9\u20ac\nline"}] \
        [file size $path] [glob -tails -directory [file dirname $path] *]
} -cleanup {
    removeDirectory result
} -result {1 10 file.txt}

test result-1.2 {read error} -body {
    catch {::devtcl::result::read_file /no/such} message options
    list [dict get $options -errorcode] [string match {cannot read*} $message]
} -result {{DEVTCL FILE READ /no/such} 1}

test result-1.3 {writing to a directory fails and leaves nothing} -setup {
    set dir [makeDirectory target]
} -body {
    catch {::devtcl::result::write_file $dir x} message options
    list [lrange [dict get $options -errorcode] 0 2] [glob -nocomplain $dir.tmp*]
} -cleanup {
    removeDirectory target
} -result {{DEVTCL FILE WRITE} {}}

test result-2.1 {format_error} -body {
    catch {error boom "" {MY CODE}} message options
    list [::devtcl::result::format_error $message] \
        [::devtcl::result::format_error $message $options] \
        [string match "*trace:*boom*" \
            [::devtcl::result::format_error $message $options 1]]
} -result [list "error: boom" "error: boom\n  code: MY CODE" 1]

cleanupTests
