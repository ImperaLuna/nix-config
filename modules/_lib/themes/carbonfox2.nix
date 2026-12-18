# Carbonfox 2 — copied from the T3 Code "CarbonFox" theme: pure black, ember-tinted darks, orange accent
rec {
  # ── Backgrounds ───────────────────────────────────────────────────────────
  bg        = "#000000";  # main background (pure black)
  bgAlt     = "#1D0600";  # secondary background, borders, selection

  # ── Foregrounds ───────────────────────────────────────────────────────────
  fg        = "#FFE9E0";  # primary text (pink-tinted cream)
  fgAlt     = "#3A1C12";  # dimmed text, inactive elements
  fgDim     = "#80736F";  # visible-but-muted: comments, autosuggestions

  # ── Accents ───────────────────────────────────────────────────────────────
  primary   = "#FD7014";  # orange — main accent, keywords, highlights
  secondary = "#be95ff";  # purple — secondary accent, vim visual mode

  # ── Functional ────────────────────────────────────────────────────────────
  info      = "#00ADB5";  # teal — commands, info, escape sequences
  error     = "#EE5396";  # pink — errors, deletions, replace cursor
  warning   = "#FAEB92";  # yellow — warnings
  success   = "#25BE6A";  # green — success, strings, insertions

  # ── Terminal ──────────────────────────────────────────────────────────────
  terminal = { background = bg; foreground = fg; };
}
