package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::result

# Run bin/devtcl. Returns {exit-code combined-output}.
proc devtcl {args} {
    set script [file join $::root bin devtcl]
    set code 0
    if {[catch {
        exec [info nameofexecutable] $script {*}$args 2>@1
    } output options]} {
        set code [lindex [dict get $options -errorcode] 2]
        regsub {\nchild process exited abnormally$} $output "" output
    }
    return [list $code $output]
}

test app-1.1 {version and help} -body {
    list [devtcl version] [lindex [devtcl --help] 0] \
        [string match "*init*test*check*version*" [devtcl --help]] \
        [string match "*Usage: devtcl init*<dir>*" [devtcl init --help]]
} -result {{0 {devtcl 0.1.0}} 0 1 1}

test app-1.2 {usage errors exit with 2} -body {
    list [lindex [devtcl] 0] [lindex [devtcl nope] 0] [lindex [devtcl init] 0]
} -result {2 2 2}

test app-2.1 {a new project passes its own tests and checks} -setup {
    set base [makeDirectory "app dir"]
    set dir [file join $base demo]
} -body {
    set init [devtcl init $dir]
    list [lindex $init 0] \
        [lsort -unique [glob -tails -directory $dir * .gitignore]] \
        [lindex [devtcl test $dir] 0] [lindex [devtcl check $dir] 0] \
        [exec [info nameofexecutable] [file join $dir src main.tcl] Ann] \
        [exec [info nameofexecutable] [file join $dir examples hello.tcl]]
} -cleanup {
    removeDirectory "app dir"
} -result {0 {.gitignore README.md examples src tests} 0 0 {Hello, Ann!} {Hello, example!}}

test app-2.2 {init never overwrites} -setup {
    set dir [makeDirectory existing]
    ::devtcl::result::write_file [file join $dir README.md] mine
} -body {
    list [lindex [devtcl init $dir] 0] [glob -tails -directory $dir *] \
        [::devtcl::result::read_file [file join $dir README.md]]
} -cleanup {
    removeDirectory existing
} -result {1 README.md mine}

test app-3.1 {failing, crashing and missing tests exit with 1} -setup {
    set dir [makeDirectory failing]
    set head "package require tcltest\nnamespace import tcltest::*\n"
} -body {
    set none [lindex [devtcl test $dir] 0]
    set file [file join $dir tests a.test.tcl]
    ::devtcl::result::write_file $file \
        "${head}test a-1 {x} {set x 1} 2\ncleanupTests\n"
    set failing [devtcl test $dir]
    ::devtcl::result::write_file $file "error boom\n"
    set crashing [devtcl test $file]
    list $none [lindex $failing 0] \
        [string match "*FAIL  a.test.tcl*0 passed, 1 failed*" $failing] \
        [lindex $crashing 0] [string match "*boom*" $crashing]
} -cleanup {
    removeDirectory failing
} -result {1 1 1 1 1}

test app-4.1 {check reports file and line} -setup {
    set dir [makeDirectory checking]
    ::devtcl::result::write_file [file join $dir lib x.tcl] \
        "proc f {} {}\neval x\n"
} -body {
    set result [devtcl check $dir]
    list [lindex $result 0] \
        [string match "*x.tcl:1: \\\[missing-provide\\\]*" $result] \
        [string match "*x.tcl:2: \\\[eval\\\]*2 problems*" $result] \
        [lindex [devtcl check $dir/none] 0]
} -cleanup {
    removeDirectory checking
} -result {1 1 1 1}

cleanupTests
