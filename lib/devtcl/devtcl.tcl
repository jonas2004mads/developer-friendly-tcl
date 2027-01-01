# devtcl - developer-experience toolkit for Tcl.
#
# Loads every module. Each one can also be required separately, for example
# "package require devtcl::json".

package require Tcl 8.6-

namespace eval ::devtcl {
    variable version 0.1.0
}

package require devtcl::result
package require devtcl::env
package require devtcl::log
package require devtcl::cli
package require devtcl::json
package require devtcl::check

package provide devtcl $::devtcl::version
