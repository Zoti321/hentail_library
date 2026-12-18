# The Flutter tooling requires that developers have CMake 3.10 or later
# installed. You should not increase this version, as doing so will cause
# the plugin to fail to compile for some customers of the plugin.
cmake_minimum_required(VERSION 3.10)

# Project-level configuration.
set(PROJECT_NAME "hentai_flutter")
project(${PROJECT_NAME} LANGUAGES CXX)

include("../cargokit/cmake/cargokit.cmake")
apply_cargokit(${PROJECT_NAME} ../rust hentai_flutter "")

# List of absolute paths to libraries that should be bundled with the plugin.
# This list could contain prebuilt libraries, or libraries created by an
# external build triggered from this build file.
get_filename_component(PLUGIN_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." REALPATH)
if(FLUTTER_TARGET_PLATFORM STREQUAL "linux-arm64")
  set(PDFIUM_PLATFORM "linux-aarch64")
else()
  set(PDFIUM_PLATFORM "linux-x86_64")
endif()
if(DEFINED ENV{HENTAI_VENDOR_DIR})
  set(PDFIUM_DIR "$ENV{HENTAI_VENDOR_DIR}")
else()
  get_filename_component(PDFIUM_DIR "${PLUGIN_ROOT}/../../core/vendor/${PDFIUM_PLATFORM}" REALPATH)
endif()
set(PDFIUM_LIBRARY "${PDFIUM_DIR}/libpdfium.so")
if(NOT EXISTS "${PDFIUM_LIBRARY}")
  message(FATAL_ERROR "Missing vendored PDFium: ${PDFIUM_LIBRARY}. Prepare core/vendor dependencies before building.")
endif()
set(hentai_flutter_bundled_libraries
  "${${PROJECT_NAME}_cargokit_lib}"
  "${PDFIUM_LIBRARY}"
  PARENT_SCOPE
)
