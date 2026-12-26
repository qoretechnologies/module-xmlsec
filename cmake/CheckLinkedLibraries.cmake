# Run after the module has been linked on macOS: stops the build if the module is linked to another copy of one of the
# given libraries than libxmlsec is.  The module and libxmlsec work on the same documents, and two copies of libxml2 can
# have different structures.
#
# -DMODULE=<path> -DXMLSEC_LIBRARY=<path> -DOTOOL=<path> -DLIBRARIES=<name>[,<name>...], as in "libxml2,libxslt"

# sets \a var to the install name of the library \a name that \a file is linked to, or to nothing
function(get_linked_library var file name)
    execute_process(COMMAND "${OTOOL}" -L "${file}" OUTPUT_VARIABLE out ERROR_VARIABLE err RESULT_VARIABLE rc)
    if (NOT rc EQUAL 0)
        message(FATAL_ERROR "cannot read the libraries of ${file}: ${err}")
    endif()
    # the first line names the file; each other line starts with white space
    if (out MATCHES "\n[ \t]+([^\n]*/${name}\\.[^/\n]*dylib) \\(")
        set(${var} "${CMAKE_MATCH_1}" PARENT_SCOPE)
    else()
        set(${var} "" PARENT_SCOPE)
    endif()
endfunction()

string(REPLACE "," ";" names "${LIBRARIES}")
foreach(name IN LISTS names)
    get_linked_library(used "${XMLSEC_LIBRARY}" "${name}")
    get_linked_library(linked "${MODULE}" "${name}")
    if (used AND NOT used STREQUAL linked)
        message(FATAL_ERROR "the module is linked to \"${linked}\", but ${XMLSEC_LIBRARY} uses \"${used}\"; set "
            "CMAKE_PREFIX_PATH to the directory where the XML Security Library and its libraries are installed")
    endif()
endforeach()
