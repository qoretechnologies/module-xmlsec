cmake_minimum_required(VERSION 3.5...3.31)

project(qore-xmlsec-module)

set (VERSION_MAJOR 1)
set (VERSION_MINOR 0)
set (VERSION_PATCH 1)

set(PROJECT_VERSION "${VERSION_MAJOR}.${VERSION_MINOR}.${VERSION_PATCH}")

set(CMAKE_MODULE_PATH ${CMAKE_SOURCE_DIR}/cmake)

find_package(Qore 1.0 REQUIRED)
find_package(XMLSec REQUIRED)

# the module calls libxml2 and libxslt itself, for the same documents as libxmlsec, so it must use the same copies of
# them (two copies of libxml2 or libxslt in one process have incompatible structures; the same libxml2 is also shared
# with the xml module in the same process).  On most platforms the copies are searched for first where libxmlsec was
# found (<prefix>/include/xmlsec1).  On macOS libxmlsec can link copies from a different prefix than its own headers
# (for example a Homebrew libxmlsec1 that links a keg-only libxslt from that library's own prefix, which the xmlsec1
# pkg-config flags do not point at), so there we read the copies libxmlsec actually links with otool and search their
# prefixes first - not pkg-config's first hit.  This covers a linked copy that lives in a prefix of its own with
# files on disk (a keg-only Homebrew libxslt, a copy in a non-default prefix).  It does not cover the system libxslt
# (/usr/lib/libxslt.1.dylib): on current macOS that exists only in the dyld shared cache, and although the SDK ships
# a link stub for it, this approach searches the copy's own prefix (/usr) rather than the SDK, so it is not matched
# and the post-build CheckLinkedLibraries test correctly still fails there - two libxslt copies on the same
# documents would be unsafe.
set(_xmlsec_saved_prefix_path "${CMAKE_PREFIX_PATH}")
get_filename_component(_xmlsec_prefix "${XMLSEC1_INCLUDE_DIR}/../.." ABSOLUTE)
if (APPLE)
    find_program(OTOOL_EXECUTABLE otool REQUIRED)
    # sets \a var to the install prefix of the library \a name that libxmlsec is linked to, or to nothing
    function(_xmlsec_get_linked_prefix var name)
        execute_process(COMMAND "${OTOOL_EXECUTABLE}" -L "${XMLSEC1_LIBRARIES}"
            OUTPUT_VARIABLE _out ERROR_VARIABLE _err RESULT_VARIABLE _rc)
        if (NOT _rc EQUAL 0)
            message(FATAL_ERROR "cannot read the libraries of ${XMLSEC1_LIBRARIES}: ${_err}")
        endif()
        # the first line names the file; each other line starts with white space and an absolute library path
        if (_out MATCHES "\n[ \t]+([^\n]*/${name}\\.[^/\n]*dylib) \\(")
            get_filename_component(_dir "${CMAKE_MATCH_1}" DIRECTORY)
            get_filename_component(_pfx "${_dir}/.." ABSOLUTE)
            set(${var} "${_pfx}" PARENT_SCOPE)
        else()
            set(${var} "" PARENT_SCOPE)
        endif()
    endfunction()
    _xmlsec_get_linked_prefix(_xmlsec_xml2_prefix libxml2)
    _xmlsec_get_linked_prefix(_xmlsec_xslt_prefix libxslt)
    # libxmlsec's own prefix is the fallback; the linked copies' prefixes are searched before it (inserted after it)
    list(INSERT CMAKE_PREFIX_PATH 0 "${_xmlsec_prefix}")
    if (_xmlsec_xml2_prefix)
        list(INSERT CMAKE_PREFIX_PATH 0 "${_xmlsec_xml2_prefix}")
    endif()
    if (_xmlsec_xslt_prefix)
        list(INSERT CMAKE_PREFIX_PATH 0 "${_xmlsec_xslt_prefix}")
    endif()
else()
    list(INSERT CMAKE_PREFIX_PATH 0 "${_xmlsec_prefix}")
endif()
find_package(LibXml2 REQUIRED)
# the module does not call libxslt if libxmlsec was built without it
if (NOT "${XMLSEC1_OPENSSL_DEFINITIONS}" MATCHES "XMLSEC_NO_XSLT")
    find_package(LibXslt REQUIRED)
    include_directories(${LIBXSLT_INCLUDE_DIR})
endif()
set(CMAKE_PREFIX_PATH "${_xmlsec_saved_prefix_path}")

option(QORE_XMLSEC_STRICT_DOCS "Fail XML Security documentation builds on warnings" OFF)

list(APPEND CMAKE_REQUIRED_LIBRARIES ${LIBXML2_LIBRARIES})

list(APPEND CMAKE_REQUIRED_LIBRARIES ${XMLSEC1_LIBRARIES})
list(APPEND CMAKE_REQUIRED_LIBRARIES ${XMLSEC1_OPENSSL_LIBRARIES})

list(APPEND CMAKE_REQUIRED_INCLUDES ${LIBXML2_INCLUDE_DIR})

list(APPEND CMAKE_REQUIRED_INCLUDES ${XMLSEC1_INCLUDE_DIR})
list(APPEND CMAKE_REQUIRED_INCLUDES ${XMLSEC1_OPENSSL_INCLUDE_DIR})

include_directories(${CMAKE_SOURCE_DIR}/src)
include_directories(${XMLSEC1_INCLUDE_DIR})
include_directories(${LIBXML2_INCLUDE_DIR})
include_directories(${QORE_INCLUDE_DIR})

# Check for C++11.
include(CheckCXXCompilerFlag)
CHECK_CXX_COMPILER_FLAG("-std=c++11" COMPILER_SUPPORTS_CXX11)
if(COMPILER_SUPPORTS_CXX11)
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++11")
else()
    message(FATAL_ERROR "The compiler ${CMAKE_CXX_COMPILER} has no C++11 support. Please use a different C++ compiler.")
endif()

# the definitions of libxmlsec for the OpenSSL library, with what it was built without (XMLSEC_NO_*); not those of the
# library without a cryptographic library (XMLSEC1_CFLAGS), which would make the module load one at run time
set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} ${XMLSEC1_OPENSSL_CFLAGS}")

if (DEFINED ENV{CXXFLAGS})
   set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} $ENV{CXXFLAGS}")
endif()

if (DEFINED ENV{XMLSEC_CXXFLAGS})
   set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} $ENV{XMLSEC_CXXFLAGS}")
endif()

set(CMAKE_POSITION_INDEPENDENT_CODE TRUE)

include_directories(${XMLSEC_INCLUDE_DIR})

set(QPP_SRC
    src/QC_XmlSec.qpp
    src/QC_XmlSecKey.qpp
    src/QC_XmlSecKeyManager.qpp
)

set(CPP_SRC
    src/xmlsec.cpp
)

set(QMOD
)

qore_wrap_qpp_value(QPP_SOURCES METALIST QPP_META_SRC ${QPP_SRC})

SET (module_name "xmlsec")

set(QORE_DOX_TMPL_SRC
  docs/mainpage.dox.tmpl
    docs/guide-xmlsec_errors.dox.tmpl
    docs/guide-xmlsec_examples.dox.tmpl
    docs/guide-xmlsec_key_types.dox.tmpl
    docs/guide-xmlsecreleasenotes.dox.tmpl
)

add_library(${module_name} MODULE ${QPP_SOURCES} ${CPP_SRC})

if (DEFINED ENV{DOXYGEN_EXECUTABLE})
    set(DOXYGEN_EXECUTABLE $ENV{DOXYGEN_EXECUTABLE})
endif()

# Restrict the public reference to generated QPP declarations and the main page.
set(MODULE_DOX_INPUT "${CMAKE_CURRENT_BINARY_DIR}/mainpage.dox")
foreach(_xmlsec_qpp IN LISTS QPP_SRC)
    get_filename_component(_xmlsec_name "${_xmlsec_qpp}" NAME_WE)
    list(APPEND MODULE_DOX_INPUT "${CMAKE_CURRENT_BINARY_DIR}/${_xmlsec_name}.dox.h")
endforeach()

list(APPEND MODULE_DOX_INPUT
    ${CMAKE_CURRENT_BINARY_DIR}/guide-xmlsec_errors.dox
    ${CMAKE_CURRENT_BINARY_DIR}/guide-xmlsec_examples.dox
    ${CMAKE_CURRENT_BINARY_DIR}/guide-xmlsec_key_types.dox
    ${CMAKE_CURRENT_BINARY_DIR}/guide-xmlsecreleasenotes.dox
)
# libxml2 and libxslt must be linked, as the module calls them: on macOS, a function of a library that is not linked is
# looked up in all libraries of the process, and the system's own libxml2, of another version, can be found before the
# right one.  Each library stands before those that it uses itself
qore_external_binary_module(${module_name} ${PROJECT_VERSION} ${XMLSEC1_OPENSSL_LIBRARIES} ${XMLSEC1_LIBRARIES}
    ${LIBXSLT_LIBRARIES} ${LIBXML2_LIBRARIES})
if (APPLE)
    find_program(OTOOL_EXECUTABLE otool REQUIRED)
    add_custom_command(TARGET ${module_name} POST_BUILD
        COMMAND "${CMAKE_COMMAND}" "-DMODULE=$<TARGET_FILE:${module_name}>" "-DXMLSEC_LIBRARY=${XMLSEC1_LIBRARIES}"
            "-DOTOOL=${OTOOL_EXECUTABLE}" "-DLIBRARIES=libxml2,libxslt"
            -P "${CMAKE_SOURCE_DIR}/cmake/CheckLinkedLibraries.cmake"
        COMMENT "Checking that the module uses the same libxml2 and libxslt as libxmlsec"
        VERBATIM
    )
endif()
#qore_user_modules("${QMOD}")
install(PROGRAMS ${SCRIPTS} DESTINATION bin)

qore_dist(${PROJECT_VERSION})

# install qpp metadata files
if (COMMAND qore_install_qpp_metadata)
    qore_install_qpp_metadata(${module_name} ${QPP_META_SRC})
else()
    install(FILES ${QPP_META_SRC}
            DESTINATION ${CMAKE_INSTALL_DATADIR}/qore/metadata)
endif()

qore_config_info()

if (DOXYGEN_FOUND)
    qore_wrap_dox(QORE_DOX_SRC ${QORE_DOX_TMPL_SRC})
    add_custom_target(QORE_MOD_DOX_FILES DEPENDS ${QORE_DOX_SRC})
    add_custom_target(XMLSEC_CHECK_DOX_INPUTS
        COMMAND ${CMAKE_COMMAND}
            "-DDOX_INPUTS=${MODULE_DOX_INPUT}"
            -P "${CMAKE_SOURCE_DIR}/cmake/CheckDoxInputs.cmake"
        COMMENT "Verifying Doxygen input files"
        VERBATIM
    )
    add_dependencies(XMLSEC_CHECK_DOX_INPUTS ${module_name} QORE_MOD_DOX_FILES)
    add_dependencies(docs-module QORE_MOD_DOX_FILES XMLSEC_CHECK_DOX_INPUTS)
    if (QORE_XMLSEC_STRICT_DOCS)
        file(APPEND "${CMAKE_BINARY_DIR}/Doxyfile" "\nWARN_AS_ERROR = FAIL_ON_WARNINGS\n")
    endif()
endif()
