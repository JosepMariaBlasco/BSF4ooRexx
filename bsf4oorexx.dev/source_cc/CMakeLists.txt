# CMakeLists.txt (according to <https://cedanet.com.au/ceda/downloads/java/jni-example.php>, 2023-02-25)
# purpose: create the native BSF4ooRexx850 library from BSF4ooRexx.cc on all platforms ooRexx runs on
#          (Windows, Linux, macOS, FreeBSD, OpenBSD, NetBSD, Solaris, AIX; Intel/AMD, ARM, s390x, ...)
#
# usage (in this directory):
#     cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
#     cmake --build build --config Release
#
#   optional:
#     -DREXX_HOME=<dir>   ooRexx installation to use (default: environment variable REXX_HOME, else
#                         the folder of "rexx" on the PATH, on Windows also rexxapi.win/win32|win64)
#     -DJAVA_HOME=<dir>   JDK for the JNI headers (default: environment variable JAVA_HOME, else
#                         the JDK of "javac" on the PATH, on macOS /usr/libexec/java_home)
#     -DBUILD_OSX_UNIVERSAL_BINARIES=ON   macOS: one library for arm64 and x86_64
#     -DCMAKE_BUILD_TYPE=Debug            defines BSF4REXX_DEBUG_VERSION (as the makefiles do)
#
# - RPATH related information for Linux & Apple, cf. (2023-03-02, rgf)
#   - <https://stackoverflow.com/questions/43551483/how-to-set-rpath-in-cmake>
#   - <https://dev.my-gate.net/2021/08/04/understanding-rpath-with-cmake/>
#   - <https://gitlab.kitware.com/cmake/community/-/wikis/doc/cmake/RPATH-handling/diff?version_id=592082d367c069c348427dafdea61696fd9eafa0>
#
# changes:
#   2026-12-17, rgf (with Claude):
#     - find ooRexx (headers, rexx and rexxapi libraries) instead of relying on default paths
#     - only the JNI headers are needed (the JVM gets loaded at runtime): a missing jawt or jvm
#       library (headless JDK) does not stop the build anymore; macOS: no outdated Apple headers
#     - fixed: include_directories(BSF4ooRexx850 PRIVATE ...) added the folders "BSF4ooRexx850" and
#       "PRIVATE"; settings are now per target
#     - defines USE_OREXX (as the makefiles), on Windows the library is named BSF4ooRexx850.dll
#       also with MinGW, MSVC uses the static runtime (/MT, as the makefiles), Unix links the
#       pthread and dl libraries, AIX gets the defines of Makefile-64-aix
#     - macOS: deployment target and architectures set before project(), where they take effect,
#       and no longer forced (can be set with -DCMAKE_OSX_DEPLOYMENT_TARGET=...)
#     - install() uses GNUInstallDirs, default build type Release

# step # 1: create BSF4ooRexx850 library (2023-02-25, rgf)

cmake_minimum_required(VERSION 3.10...3.31)

set(CMAKE_VERBOSE_MAKEFILE on)  # show make's commands for debugging

# macOS: must be set before project() to take effect (ignored on other platforms)
if (NOT CMAKE_OSX_DEPLOYMENT_TARGET)
    set(CMAKE_OSX_DEPLOYMENT_TARGET 10.13 CACHE STRING "minimum macOS version (arm64: at least 11)")
endif ()
option(BUILD_OSX_UNIVERSAL_BINARIES "macOS: build a universal library (arm64 and x86_64)" OFF)
if (BUILD_OSX_UNIVERSAL_BINARIES AND NOT CMAKE_OSX_ARCHITECTURES)
    set(CMAKE_OSX_ARCHITECTURES arm64 x86_64 CACHE STRING "macOS architectures" FORCE)
endif ()

project(BSF4ooRexx850 VERSION 0.2 LANGUAGES CXX)

if (NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)     # single configuration generators
    set(CMAKE_BUILD_TYPE Release CACHE STRING "build type" FORCE)
endif ()

# define BSF4Rexx bitness
if (CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(BSF4REXX_BITNESS "64")
else ()
    set(BSF4REXX_BITNESS "32")
endif ()


## --- ooRexx section: oorexxapi.h, rexx and rexxapi libraries ---
if (NOT REXX_HOME AND DEFINED ENV{REXX_HOME})
    file(TO_CMAKE_PATH "$ENV{REXX_HOME}" REXX_HOME)
endif ()
set(REXX_HOME "${REXX_HOME}" CACHE PATH "ooRexx installation directory (optional)")

set(OOREXX_HINTS)
if (REXX_HOME)
    list(APPEND OOREXX_HINTS "${REXX_HOME}")
endif ()
find_program(REXX_EXECUTABLE NAMES rexx HINTS "${REXX_HOME}" "${REXX_HOME}/bin")
if (REXX_EXECUTABLE)
    get_filename_component(REXX_BIN_DIR "${REXX_EXECUTABLE}" REALPATH)    # resolve symbolic links
    get_filename_component(REXX_BIN_DIR "${REXX_BIN_DIR}" DIRECTORY)
    get_filename_component(REXX_PARENT_DIR "${REXX_BIN_DIR}" DIRECTORY)
    list(APPEND OOREXX_HINTS "${REXX_BIN_DIR}" "${REXX_PARENT_DIR}")
endif ()
if (WIN32)  # copies of the ooRexx API files in this directory
    list(APPEND OOREXX_HINTS "${CMAKE_CURRENT_SOURCE_DIR}/rexxapi.win/win${BSF4REXX_BITNESS}")
endif ()
list(APPEND OOREXX_HINTS /opt/ooRexx /usr/local /opt/local /usr/pkg /Applications/ooRexx5)

find_path(OOREXX_INCLUDE_DIR oorexxapi.h
          HINTS ${OOREXX_HINTS} PATH_SUFFIXES api include include/ooRexx)
find_library(OOREXX_REXX_LIBRARY NAMES rexx
          HINTS ${OOREXX_HINTS} PATH_SUFFIXES api lib lib64 lib/ooRexx)
find_library(OOREXX_REXXAPI_LIBRARY NAMES rexxapi
          HINTS ${OOREXX_HINTS} PATH_SUFFIXES api lib lib64 lib/ooRexx)

message(STATUS "    REXX_HOME               = ${REXX_HOME}")
message(STATUS "    REXX_EXECUTABLE         = ${REXX_EXECUTABLE}")
message(STATUS "    OOREXX_INCLUDE_DIR      = ${OOREXX_INCLUDE_DIR}")
message(STATUS "    OOREXX_REXX_LIBRARY     = ${OOREXX_REXX_LIBRARY}")
message(STATUS "    OOREXX_REXXAPI_LIBRARY  = ${OOREXX_REXXAPI_LIBRARY}")
if (NOT OOREXX_INCLUDE_DIR OR NOT OOREXX_REXX_LIBRARY OR NOT OOREXX_REXXAPI_LIBRARY)
    message(FATAL_ERROR "ooRexx (oorexxapi.h, rexx and rexxapi libraries) not found: "
                        "use -DREXX_HOME=<ooRexx installation directory>")
endif ()


## --- Java section ---
# JDK to use: JAVA_HOME (CMake or environment variable), else macOS' java_home, else the JDK of javac
if (NOT JAVA_HOME AND NOT DEFINED ENV{JAVA_HOME})
    if (APPLE AND EXISTS /usr/libexec/java_home)    # /usr/bin/javac is only a stub on macOS
        execute_process(COMMAND /usr/libexec/java_home OUTPUT_VARIABLE JAVA_HOME
                        OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
    else ()
        find_program(JAVAC_IN_PATH javac)
        if (JAVAC_IN_PATH)
            get_filename_component(JAVA_HOME "${JAVAC_IN_PATH}" REALPATH)
            get_filename_component(JAVA_HOME "${JAVA_HOME}" DIRECTORY)  # bin
            get_filename_component(JAVA_HOME "${JAVA_HOME}" DIRECTORY)  # JDK
        endif ()
    endif ()
endif ()

# testing finding Java (eventually we can add compiling Java sources, doing "javac -h" etc.)
find_package(Java 1.8)  # BSF4ooRexx850 has Java "8" a.k.a. "1.8" as minimum

if (JAVA_HOME)
    message(STATUS "    JAVA_HOME               = ${JAVA_HOME}")
else ()
    message(STATUS "    JAVA_HOME               = $ENV{JAVA_HOME} (environment variable)")
endif ()
message(STATUS "    Java_JAVA_EXECUTABLE    = ${Java_JAVA_EXECUTABLE}")
message(STATUS "    Java_JAVAC_EXECUTABLE   = ${Java_JAVAC_EXECUTABLE}")
message(STATUS "    Java_VERSION_STRING     = ${Java_VERSION_STRING}")

# --- Java native interface (JNI) section ---
# only the headers jni.h and jni_md.h are needed, the JVM gets loaded at runtime, hence not REQUIRED
# (FindJNI fails, if it does not find the jawt or jvm library, e.g. in a headless JDK)
find_package(JNI)
message(STATUS "    JAVA_INCLUDE_PATH       = ${JAVA_INCLUDE_PATH}")
message(STATUS "    JAVA_INCLUDE_PATH2      = ${JAVA_INCLUDE_PATH2}")
if (NOT JAVA_INCLUDE_PATH OR NOT JAVA_INCLUDE_PATH2)
    message(FATAL_ERROR "JNI headers (jni.h, jni_md.h) not found: use -DJAVA_HOME=<JDK directory>")
endif ()


## --- the library ---
add_library(BSF4ooRexx850 SHARED BSF4ooRexx.cc)

target_include_directories(BSF4ooRexx850 PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}"                       # org_rexxla_bsf_engines_rexx_*.h
    "${OOREXX_INCLUDE_DIR}" "${JAVA_INCLUDE_PATH}" "${JAVA_INCLUDE_PATH2}")

target_compile_definitions(BSF4ooRexx850 PRIVATE
    BSF4REXX_${BSF4REXX_BITNESS}_BIT USE_OREXX
    $<$<CONFIG:Debug>:BSF4REXX_DEBUG_VERSION>)

target_link_libraries(BSF4ooRexx850 PRIVATE "${OOREXX_REXX_LIBRARY}" "${OOREXX_REXXAPI_LIBRARY}")

if (WIN32)
    target_compile_definitions(BSF4ooRexx850 PRIVATE WINDOWS
        _CRT_SECURE_NO_WARNINGS _CRT_SECURE_NO_DEPRECATE _CRT_NONSTDC_NO_DEPRECATE)
    set_target_properties(BSF4ooRexx850 PROPERTIES PREFIX "")   # MinGW: no "lib" prefix
    if (MSVC)   # static runtime as the makefiles (/MT, /MTd): no Visual C++ runtime DLL needed
        set_property(TARGET BSF4ooRexx850 PROPERTY
                     MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    endif ()

else () # UNIX
    target_compile_definitions(BSF4ooRexx850 PRIVATE UNIX)
    if (CMAKE_SYSTEM_NAME STREQUAL "AIX")
        target_compile_definitions(BSF4ooRexx850 PRIVATE AIX61 _ALL_SOURCE)
    endif ()
    find_package(Threads REQUIRED)
    target_link_libraries(BSF4ooRexx850 PRIVATE Threads::Threads ${CMAKE_DL_LIBS})

    # ad RPATH, cf. <https://gitlab.kitware.com/cmake/community/-/wikis/doc/cmake/RPATH-handling>
    # (AIX has no $ORIGIN, it uses the library search path, LIBPATH)
    if (NOT CMAKE_SYSTEM_NAME STREQUAL "AIX")
        get_filename_component(OOREXX_LIB_DIR "${OOREXX_REXX_LIBRARY}" DIRECTORY)
        if (APPLE)
            # check rpath: otool -l libBSF4ooRexx850.dylib | grep -3 PATH
            set(B4R_RPATH "@loader_path;@loader_path/../lib;/usr/local/lib;/opt/ooRexx/lib;/Library/Frameworks/ooRexx.framework/Libraries")
        else () # not all Unixes may define $ORIGIN
            # check rpath: objdump -p libBSF4ooRexx850.so | grep PATH
            set(B4R_RPATH "$ORIGIN;$ORIGIN/../lib;/usr/local/lib64;/usr/lib64;/usr/local/lib;/usr/lib;/opt/ooRexx/lib")
        endif ()
        list(FIND B4R_RPATH "${OOREXX_LIB_DIR}" B4R_POS)
        if (B4R_POS EQUAL -1)
            list(APPEND B4R_RPATH "${OOREXX_LIB_DIR}")  # where the ooRexx libraries were found
        endif ()
        message(STATUS "    INSTALL_RPATH           = ${B4R_RPATH}")
        set_target_properties(BSF4ooRexx850 PROPERTIES
            SKIP_BUILD_RPATH         FALSE  # use, i.e. don't skip the full RPATH for the build tree
            BUILD_WITH_INSTALL_RPATH TRUE   # Linux: will set RUNPATH, installed library to RPATH instead
            INSTALL_RPATH            "${B4R_RPATH}")
    endif ()
endif ()

get_target_property(B4R_DEFS BSF4ooRexx850 COMPILE_DEFINITIONS)
message(STATUS "... compile definitions: [${B4R_DEFS}]")


## install-rule just for testing purposes, to test installing in build dir use:
##         make DESTDIR=. install -> ./usr/local/lib/libBSF4ooRexx850.so
## NOTE: - Linux: the build version sets RUNPATH, installing changes it to RPATH !
include(GNUInstallDirs)
install(TARGETS BSF4ooRexx850
        RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}     # Windows: the DLL
        LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}     # Unix: the shared library
        ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR})    # Windows: the import library
# done.
