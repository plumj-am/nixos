_: {
  formatters = {
    oxfmt = {
      "$schema" =
        "https://raw.githubusercontent.com/oxc-project/oxc/refs/heads/main/npm/oxfmt/configuration_schema.json";
      bracketSameLine = true;
      printWidth = 100;
      semi = true;
      tabWidth = 3;
      useTabs = true;
    };

    taplo = {
      align_entries = true;
      column_width = 100;
      compact_arrays = false;
      reorder_inline_tables = true;
      reorder_keys = true;
    };

    nufmt = # nuon
      ''
        {
          indent: 3
          indent_char: "space"
          line_length: 100
          margin: 1
        }
      '';
  };
}
