{
  "$schema": "https://zed.dev/schema/themes/v0.2.0.json",
  "name": "Omarchy",
  "author": "Omarchy",
  "themes": [
    {
      "name": "Omarchy",
      "appearance": "{{ mode }}",
      "style": {
        "border": "{{ lighter_background }}",
        "border.variant": "{{ dark_background }}",
        "border.focused": "{{ accent }}",
        "border.selected": "{{ accent }}",
        "border.transparent": "#00000000",
        "border.disabled": "{{ darker_background }}",
        "elevated_surface.background": "{{ lighter_background }}",
        "surface.background": "{{ dark_background }}",
        "background": "{{ background }}",
        "element.background": "{{ dark_background }}",
        "element.hover": "{{ lighter_background }}",
        "element.active": "{{ selection }}",
        "element.selected": "{{ selection }}",
        "element.disabled": "{{ darker_background }}",
        "drop_target.background": "{{ accent }}33",
        "ghost_element.background": "#00000000",
        "ghost_element.hover": "{{ lighter_background }}88",
        "ghost_element.active": "{{ selection }}",
        "ghost_element.selected": "{{ selection }}",
        "ghost_element.disabled": "{{ darker_background }}",
        "text": "{{ foreground }}",
        "text.muted": "{{ light_foreground }}",
        "text.placeholder": "{{ dark_foreground }}",
        "text.disabled": "{{ muted }}",
        "text.accent": "{{ accent }}",
        "icon": "{{ foreground }}",
        "icon.muted": "{{ light_foreground }}",
        "icon.disabled": "{{ muted }}",
        "icon.placeholder": "{{ dark_foreground }}",
        "icon.accent": "{{ accent }}",
        "status_bar.background": "{{ darker_background }}",
        "title_bar.background": "{{ darker_background }}",
        "title_bar.inactive_background": "{{ darker_background }}",
        "toolbar.background": "{{ background }}",
        "tab_bar.background": "{{ dark_background }}",
        "tab.inactive_background": "{{ dark_background }}",
        "tab.active_background": "{{ background }}",
        "search.match_background": "{{ accent }}44",
        "panel.background": "{{ dark_background }}",
        "panel.focused_border": "{{ accent }}",
        "pane.focused_border": "{{ accent }}",
        "scrollbar.thumb.background": "{{ muted }}66",
        "scrollbar.thumb.hover_background": "{{ muted }}aa",
        "scrollbar.thumb.border": "#00000000",
        "scrollbar.track.background": "#00000000",
        "scrollbar.track.border": "{{ lighter_background }}44",
        "editor.foreground": "{{ foreground }}",
        "editor.background": "{{ background }}",
        "editor.gutter.background": "{{ background }}",
        "editor.subheader.background": "{{ dark_background }}",
        "editor.active_line.background": "{{ lighter_background }}66",
        "editor.highlighted_line.background": "{{ lighter_background }}88",
        "editor.line_number": "{{ dark_foreground }}",
        "editor.active_line_number": "{{ accent }}",
        "editor.hover_line_number": "{{ foreground }}",
        "editor.invisible": "{{ muted }}88",
        "editor.wrap_guide": "{{ lighter_background }}66",
        "editor.active_wrap_guide": "{{ muted }}88",
        "editor.document_highlight.read_background": "{{ selection }}88",
        "editor.document_highlight.write_background": "{{ accent }}33",
        "terminal.background": "{{ background }}",
        "terminal.foreground": "{{ foreground }}",
        "terminal.bright_foreground": "{{ bright_foreground }}",
        "terminal.dim_foreground": "{{ dark_foreground }}",
        "terminal.ansi.black": "{{ color0 }}",
        "terminal.ansi.bright_black": "{{ color8 }}",
        "terminal.ansi.dim_black": "{{ darker_background }}",
        "terminal.ansi.red": "{{ red }}",
        "terminal.ansi.bright_red": "{{ bright_red }}",
        "terminal.ansi.dim_red": "{{ red }}aa",
        "terminal.ansi.green": "{{ green }}",
        "terminal.ansi.bright_green": "{{ bright_green }}",
        "terminal.ansi.dim_green": "{{ green }}aa",
        "terminal.ansi.yellow": "{{ yellow }}",
        "terminal.ansi.bright_yellow": "{{ bright_yellow }}",
        "terminal.ansi.dim_yellow": "{{ yellow }}aa",
        "terminal.ansi.blue": "{{ blue }}",
        "terminal.ansi.bright_blue": "{{ bright_blue }}",
        "terminal.ansi.dim_blue": "{{ blue }}aa",
        "terminal.ansi.magenta": "{{ magenta }}",
        "terminal.ansi.bright_magenta": "{{ bright_magenta }}",
        "terminal.ansi.dim_magenta": "{{ magenta }}aa",
        "terminal.ansi.cyan": "{{ cyan }}",
        "terminal.ansi.bright_cyan": "{{ bright_cyan }}",
        "terminal.ansi.dim_cyan": "{{ cyan }}aa",
        "terminal.ansi.white": "{{ color7 }}",
        "terminal.ansi.bright_white": "{{ color15 }}",
        "terminal.ansi.dim_white": "{{ dark_foreground }}",
        "link_text.hover": "{{ accent }}",
        "conflict": "{{ orange }}",
        "conflict.background": "{{ orange }}22",
        "conflict.border": "{{ orange }}",
        "created": "{{ green }}",
        "created.background": "{{ green }}22",
        "created.border": "{{ green }}",
        "deleted": "{{ red }}",
        "deleted.background": "{{ red }}22",
        "deleted.border": "{{ red }}",
        "error": "{{ red }}",
        "error.background": "{{ red }}22",
        "error.border": "{{ red }}",
        "hidden": "{{ muted }}",
        "hidden.background": "{{ dark_background }}",
        "hidden.border": "{{ lighter_background }}",
        "hint": "{{ cyan }}",
        "hint.background": "{{ cyan }}22",
        "hint.border": "{{ cyan }}",
        "ignored": "{{ muted }}",
        "ignored.background": "{{ dark_background }}",
        "ignored.border": "{{ lighter_background }}",
        "info": "{{ blue }}",
        "info.background": "{{ blue }}22",
        "info.border": "{{ blue }}",
        "modified": "{{ yellow }}",
        "modified.background": "{{ yellow }}22",
        "modified.border": "{{ yellow }}",
        "predictive": "{{ dark_foreground }}",
        "predictive.background": "{{ dark_background }}",
        "predictive.border": "{{ lighter_background }}",
        "renamed": "{{ cyan }}",
        "renamed.background": "{{ cyan }}22",
        "renamed.border": "{{ cyan }}",
        "success": "{{ green }}",
        "success.background": "{{ green }}22",
        "success.border": "{{ green }}",
        "unreachable": "{{ muted }}",
        "unreachable.background": "{{ dark_background }}",
        "unreachable.border": "{{ lighter_background }}",
        "warning": "{{ yellow }}",
        "warning.background": "{{ yellow }}22",
        "warning.border": "{{ yellow }}",
        "players": [
          {
            "cursor": "{{ cursor }}",
            "background": "{{ accent }}",
            "selection": "{{ selection }}99"
          },
          {
            "cursor": "{{ magenta }}",
            "background": "{{ magenta }}",
            "selection": "{{ magenta }}33"
          },
          {
            "cursor": "{{ green }}",
            "background": "{{ green }}",
            "selection": "{{ green }}33"
          },
          {
            "cursor": "{{ orange }}",
            "background": "{{ orange }}",
            "selection": "{{ orange }}33"
          },
          {
            "cursor": "{{ cyan }}",
            "background": "{{ cyan }}",
            "selection": "{{ cyan }}33"
          },
          {
            "cursor": "{{ yellow }}",
            "background": "{{ yellow }}",
            "selection": "{{ yellow }}33"
          }
        ],
        "syntax": {
          "attribute": {
            "color": "{{ yellow }}",
            "font_style": null,
            "font_weight": null
          },
          "boolean": {
            "color": "{{ orange }}",
            "font_style": null,
            "font_weight": null
          },
          "comment": {
            "color": "{{ dark_foreground }}",
            "font_style": "italic",
            "font_weight": null
          },
          "comment.doc": {
            "color": "{{ dark_foreground }}",
            "font_style": "italic",
            "font_weight": null
          },
          "constant": {
            "color": "{{ orange }}",
            "font_style": null,
            "font_weight": null
          },
          "constructor": {
            "color": "{{ blue }}",
            "font_style": null,
            "font_weight": null
          },
          "embedded": {
            "color": "{{ foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "emphasis": {
            "color": "{{ red }}",
            "font_style": "italic",
            "font_weight": null
          },
          "emphasis.strong": {
            "color": "{{ orange }}",
            "font_style": null,
            "font_weight": 700
          },
          "enum": {
            "color": "{{ yellow }}",
            "font_style": null,
            "font_weight": null
          },
          "function": {
            "color": "{{ blue }}",
            "font_style": null,
            "font_weight": null
          },
          "hint": {
            "color": "{{ dark_foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "keyword": {
            "color": "{{ magenta }}",
            "font_style": null,
            "font_weight": null
          },
          "label": {
            "color": "{{ cyan }}",
            "font_style": null,
            "font_weight": null
          },
          "link_text": {
            "color": "{{ blue }}",
            "font_style": null,
            "font_weight": null
          },
          "link_uri": {
            "color": "{{ cyan }}",
            "font_style": "italic",
            "font_weight": null
          },
          "number": {
            "color": "{{ orange }}",
            "font_style": null,
            "font_weight": null
          },
          "operator": {
            "color": "{{ cyan }}",
            "font_style": null,
            "font_weight": null
          },
          "predictive": {
            "color": "{{ dark_foreground }}",
            "font_style": "italic",
            "font_weight": null
          },
          "preproc": {
            "color": "{{ magenta }}",
            "font_style": null,
            "font_weight": null
          },
          "primary": {
            "color": "{{ foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "property": {
            "color": "{{ cyan }}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation": {
            "color": "{{ light_foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.bracket": {
            "color": "{{ light_foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.delimiter": {
            "color": "{{ light_foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.list_marker": {
            "color": "{{ accent }}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.special": {
            "color": "{{ magenta }}",
            "font_style": null,
            "font_weight": null
          },
          "string": {
            "color": "{{ green }}",
            "font_style": null,
            "font_weight": null
          },
          "string.escape": {
            "color": "{{ magenta }}",
            "font_style": null,
            "font_weight": null
          },
          "string.regex": {
            "color": "{{ orange }}",
            "font_style": null,
            "font_weight": null
          },
          "string.special": {
            "color": "{{ cyan }}",
            "font_style": null,
            "font_weight": null
          },
          "string.special.symbol": {
            "color": "{{ red }}",
            "font_style": null,
            "font_weight": null
          },
          "tag": {
            "color": "{{ blue }}",
            "font_style": null,
            "font_weight": null
          },
          "text.literal": {
            "color": "{{ green }}",
            "font_style": null,
            "font_weight": null
          },
          "title": {
            "color": "{{ accent }}",
            "font_style": null,
            "font_weight": 700
          },
          "type": {
            "color": "{{ yellow }}",
            "font_style": null,
            "font_weight": null
          },
          "variable": {
            "color": "{{ foreground }}",
            "font_style": null,
            "font_weight": null
          },
          "variable.special": {
            "color": "{{ red }}",
            "font_style": null,
            "font_weight": null
          },
          "variant": {
            "color": "{{ cyan }}",
            "font_style": null,
            "font_weight": null
          }
        }
      }
    }
  ]
}
