-- QML language server from Qt Declarative
-- https://doc.qt.io/qt-6/qtqml-tooling-qmlls.html

-- `-E` also reads QML_IMPORT_PATH. modules/editors/vim.nix exports it from
-- qtdeclarative so Qt QML imports resolve outside a CMake project.
---@type minimal.lsp.config
return {
  cmd = { 'qmlls', '-E' },
  filetypes = { 'qml' },
  root_markers = { 'CMakeLists.txt', '.qmlls.ini', 'qmldir', 'shell.qml' },
}
