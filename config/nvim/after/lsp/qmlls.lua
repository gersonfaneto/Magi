-- QML language server from Qt Declarative
-- https://doc.qt.io/qt-6/qtqml-tooling-qmlls.html

-- `-E` also reads QML_IMPORT_PATH, which modules/editors/vim.nix points at
-- Qt's QML tree so imports resolve outside a CMake project.
---@type minimal.lsp.config
return {
  cmd = { 'qmlls', '-E' },
  filetypes = { 'qml' },
  root_markers = { 'CMakeLists.txt', '.qmlls.ini', 'qmldir', 'shell.qml' },
}
