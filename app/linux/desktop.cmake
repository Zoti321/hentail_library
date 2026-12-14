# Keep the desktop ID aligned with GTK even when the release tarball moves.
set(DESKTOP_ENTRY "${APPLICATION_ID}.desktop")
configure_file("${CMAKE_CURRENT_LIST_DIR}/eromi.desktop.in"
  "${CMAKE_CURRENT_BINARY_DIR}/${DESKTOP_ENTRY}" @ONLY NEWLINE_STYLE UNIX)

install(FILES "${CMAKE_CURRENT_BINARY_DIR}/${DESKTOP_ENTRY}"
  DESTINATION share/applications COMPONENT Runtime)
install(DIRECTORY "${CMAKE_CURRENT_LIST_DIR}/../assets/icons/linux/hicolor"
  DESTINATION share/icons COMPONENT Runtime)

configure_file("${CMAKE_CURRENT_LIST_DIR}/install-desktop.sh.in"
  "${CMAKE_CURRENT_BINARY_DIR}/install-desktop.sh" @ONLY NEWLINE_STYLE UNIX)
install(PROGRAMS "${CMAKE_CURRENT_BINARY_DIR}/install-desktop.sh"
  DESTINATION . COMPONENT Runtime)
