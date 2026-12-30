# Upgrading to ActiveMail 3.0

## Gemfile

```ruby
gem 'activemail', '~> 3.0'
```

Ruby 3.3 or later and Premailer 1.36 or later are required. Compiling the stylesheet
needs Dart Sass 1.79 or later. Under Propshaft, run
`rake activemail:tokens:export` again: it now writes
`app/assets/stylesheets/_activemail_tokens.scss`. Under Propshaft and Sprockets alike,
delete `app/assets/stylesheets/activemail/_activemail_tokens.scss`, written by earlier
versions: ejected partials would keep reading it.

The generators are now called `activemail:install`, `activemail:views`,
`activemail:styles` and `activemail:component`, no longer `active_mail:*`.

## Grid

`<columns>` renders a `<div class="column small-N">` box around a table whose
cell carries `columns` and your own `class`, `style` and attributes.

| 2.x | 3.0 |
|---|---|
| `th.columns`, `th.menu-item`, `th.callout-inner` in CSS or tests | `.columns`, `.menu-item`, `.callout-inner` (all `<td>`) |
| `.large-N`, `.first`, `.last` | none: use your own class |
| `.columns.small-N` | `.small-N`: it is on the `.column` box, no longer on the cell |
| `.row > tbody > tr > .columns` | `.row .columns`: the cell is in a table of its own |
| `!important` to change a column padding | a single class is enough, except on phones where stacked gutters are `!important`. Around a nested grid, change the spacing token: a wider padding of your own makes its columns stack |
| `style="vertical-align:…"` on a `<columns>` | `valign="middle"` or `valign="bottom"` |
| `margin`, `width` or `max-width` in the `style` of a `<columns>` | no effect on the column: use `large="N"`, or `padding` |
| `width` or `max-width` with `!important` in a class of a `<columns>` | no effect on the column: use `large="N"`, or `padding` |
| `min-height` in the `style` of a `<columns>` | no effect: use `height`, which a cell treats as a minimum |
| `text-center` or `font-weight` on a `<columns>`: reset by its inner cell | applied to its text |
| `width` attribute of a `<columns>` | ignored: use `large="N"` |
| `.show-for-large` in CSS, to target a column | `.column-for-large` |
| `$am-gutter`, `$am-container-gutter` | `config.tokens.spacing :sm` and `:container_gutter` |

- `<columns>` renders a block: keep it inside a `<row>`, never directly under
  your own `<tr>`. Beside it, write your own `<td>` outside `<raw>`: inside one, the
  column drops below it.
- A template tag between two `<columns>` (`{% if %}`, `{{#if}}`) must be in a `<raw>`:
  bare, it ends the line and the columns stack. So does anything visible between them:
  text, a `<br>`, a `<spacer>`. Put it inside a column.
- A `<raw>` condition around a `<columns>` needs a parent that holds only columns,
  such as a `<row>`. For two alternative columns, put the condition inside a single
  `<columns>`: every column written counts towards the line.
- Put a table for Outlook only (`<!--[if mso]>`) that is under a condition outside the
  `<row>`: inside, it can crush the columns there.
- On phones, stacked columns are full width, and `small="N"` now applies. Where
  the columns must stack, replace it with `large="N"`: without either, the column
  shares the rest of its line. Narrow columns used to share a line there, three
  `large="2"` or two `large="3"`: add `small="4"` or `small="6"` to keep that.
- Remove your own mobile rules that stacked `.columns` (`display: block; width: 100%`):
  they now apply to the padded cell and make the email scroll sideways.
- A `<columns>` hidden by its `style` or by a class of your own keeps its box: a hole on desktop, a blank
  line on a phone. Use `show-for-large` or `hide-for-large`, which also hide the box.
- `hide-for-large` on a `<div>` or a `<p>` now sets `display: block` on phones, over the
  `display` of a class of your own: set yours on an element inside it.
- Columns without `large` or `small` share the rest of their line.
- The `sm`, `md` and `container_gutter` spacing tokens must be in `px` (`'16px'`, not
  `'16'`), and not negative. The other spacings and the radii take any unit, but
  setting one without a unit, or with a space before it (`'24 px'`), raises.
- An inliner of your own, or `premailer-rails` next to `config.inliner = :null`,
  must not reformat the HTML: a line break between two columns renders as a space
  and wraps the row.

## Components

| 2.x | 3.0 |
|---|---|
| `.info-box td` | `.info-box-inner` |
| `.h-line` on the table | `.h-line` on the cell |
| `.spacer.show-for-large` | `.spacer`, inside a `.show-for-large` box |
| `style` of a `<button>` on the link | `background`, `border`, `border-radius`, `box-shadow` on the cell, the `padding` shorthand on both, the rest on the link, `padding-left` and the like included: Outlook for Windows ignores them there |
| `class` and `style` of an `<info-box>` or `<h-line>` on the table | on the cell: `margin` and `width` no longer act on the table |
| `style` of a `<callout>` on the table, its `class` on the cell | both on the cell: `margin` and `width` no longer act on the table |
| `.menu { width: auto !important }` | gone: a `table { width: 100% }` of your own now applies to a `<menu>` |
| `Components::ButtonRenderer` | `Components::Button` |

The text of a `<menu>` or a `<callout>` is no longer bold, nor centred in a
`<callout>`: that came from the `<th>`. Add `font-weight: bold` to `.menu-item` or
`.callout-inner`, and `text-align: center` to the latter, to keep it.

A `<spacer>` with `size-sm` or `size-lg` now holds Outlook comments, which cannot be
nested: inside your own `<!--[if !mso]><!-->` block, use `size`.

`<info-box>` needs the framework stylesheet: it has no inline colours of its own,
so tokens given to a dedicated `Core` do not reach it.

The default dark rules repaint the button cell, so a `background` set in the
`style` of a `<button>` no longer shows in dark mode. Give the button a class and
restore its fill with `am-dark`:

```scss
@include am.am-dark {
  .danger table td { background: #cc0000 !important; }
}
```

Do not chain classes there: Outlook.com only renames the first one. For the same
reason, the dark rules of the secondary style now use `.button-secondary` instead of
`.button.secondary` and `.cta.secondary`.

`$am-button-radius`, `$am-button-primary-border` and `$am-button-secondary-border`
had no effect and are gone: use `config.tokens` (`radius :button`,
`color :primary_border`, `color :secondary_border`).

## Layouts

Regenerate ejected copies of `layouts/activemail/*`, except `_head` and `_footer`,
which did not change: keep yours. A layout of your own can
drop its copy of the document:

```erb
<%= render layout: "layouts/activemail/document", locals: { stylesheets: ["emails/emails"] } do %>
  <container><%= yield %></container>
<% end %>
```

`<body>` carries the `body` class.

## Styles

- Fonts are inlined on `body`, `.body`, `.container`, `.columns` and headings:
  text outside those needs its own `font-family`. A font you set on `table, td` no
  longer reaches the text of a column: use `config.tokens.font :body`, or `.columns`.
- Outlook for Windows uses a single font for all the text, headings included:
  `config.tokens.font :outlook`, `Arial, sans-serif` by default. Set it if you
  customised `body` or `heading`.
- The `am-dark-rules` mixin is gone: include `am-dark`, which also replaces your copies
  of the dark mixin and of the `[data-ogsc]` media query:

  ```scss
  @use "activemail/activemail" as am;

  @include am.am-dark {
    .panel { background-color: am.$am-dark-panel !important; }
  }
  ```

- Ejected SCSS partials (`activemail:styles`) must be re-ejected. The token bridge
  `_activemail_tokens.scss.erb` now comes with them, so Sprockets compiles them
  without another step.
- The text color is on `.body`, a class the document also sets on the `<div>` below
  `<body>`, for the clients that drop `<body>`: a color you set on `body` alone no
  longer reaches the text. Use `config.tokens.color :text`. A layout that does not
  wrap `layouts/activemail/_document` needs the class on an element below `<body>`.
- Images with a `width` attribute have `height: auto`, so a `height` attribute no
  longer distorts them on a phone. Yahoo and AOL may still do so, as they turn `height`
  into `min-height`: give an image a `width` alone. To force a height, set it in the
  `style` of the image or with `img.logo`: `.logo` alone is less specific than `img[width]`.

## Inliner

`config.inliner = :roadie` raises an `ArgumentError`: use `:premailer`, or your
own `ActiveMail::Inliner::Base` subclass.

`ActiveMail::Core::INTERIM_TH_TAG` is gone: a component of your own can write its
`<td>` directly.

## Quality

New rules can fail emails that passed: `head_style_size` (past 16,384 characters in
total, Gmail drops the `<style>` block that passes the limit and every one after it), `adjacent_braces` (Outlook.com and the Outlook apps drop
everything after a `}}`), `gmail_syntax` and `img_width` (Outlook for Windows needs a numeric `width`
attribute). `gmail_syntax` refuses what makes Gmail drop a whole `<style>` block:
`oklch()`, `color-mix()` and the like, `rgb()` or `hsl()` without commas, `:is()`,
`:where()`, `:not(.a, .b)`, `[href$=".pdf" i]`, `@media (width >= 500px)`, `!IMPORTANT` in
capitals, the `unicode-range` notations of minifiers, such as `u+??`, and unbalanced
braces. In `style` attributes,
`unsupported_color` also refuses `rgba()`, `rgb(0 128 0)`, `#RRGGBBAA`, `oklch()`,
`lab()`, `hwb()` and `cross-fade()`: write `#RRGGBB`. Disable any with `Guard.new(disable: [...])` or
exempt a preview with `rule_exemptions`. `BuiltinRules::UNSUPPORTED_COLOR` moved
to `BuiltinStyleRules`. A rule of your own that has the name of a new one raises an
`ArgumentError`: rename it, or disable ours.

The guard reads the delivered email, after Premailer has rewritten the `border` and
`background` shorthands. Colors written without commas can be lost there, without a
violation: `border: 1px solid rgb(0 128 0)`, `border: 1px solid color(display-p3 0 1 0)`
and `background: oklch(60% 0.1 200)` lose their color, and `color-mix(in srgb, red, blue)`
is delivered as red. Use `border-color` and `background-color`, which the guard sees.
Also lost are the rules outside a media query whose selector it cannot match, such as
`p:not(.a, .b)` or `[href$=".pdf" i]`.

A `background-color` in `rgb()` stays in the `style` attribute instead of becoming a
`bgcolor`: write it in hexadecimal to keep the attribute.

---

# Upgrading to ActiveMail 2.1

## Gemfile

```ruby
gem 'activemail', '~> 2.1'
```

## Outer gutter

Rows now keep content off the screen edge: the first and last column of a row
get a 16px (`container_gutter`) border-box padding on their outer side, inlined
like every other framework rule. Columns still sum to `container_width`; the
text area is 16px narrower on each side.

- To keep edge-to-edge columns: `config.tokens.spacing :container_gutter, '0px'`
  (or `$am-container-gutter: 0`).
- Content you padded by hand to avoid the edge now has the padding twice:
  remove it.
- A nested row does not repeat the outer gutter. The `.columns.first.last` SCSS
  rule is gone; ejected `_grid.scss` copies (`activemail:styles`) must be
  re-ejected.

## Outlook markup

- Conditional comments are `<!--[if mso]>` (`mso` alone targets Outlook
  for Windows). Tests matching `[if mso | IE]` must change.
- Each column ghost cell wraps its column in a `<table><tr>`. A nested column
  is sized against the content box of its enclosing column: `large="6"` in a
  lone `large="6"` is 134px (300px minus two 16px gutters, halved), not 300px.

## Buttons

- The fill and the radius are on the cell, not on the `<a>`. The `<a>` carries
  `display:inline-block`, `font-family` (the `body` font token) and
  `line-height:1.25`; the cell gets `mso-padding-alt`.
- A dark-mode override of the button fill must target `table td`, not `a`.

## Layouts

The `<head>` of the default layout moved to `layouts/activemail/_document_head`,
with `<title><%= message.subject %></title>`. The generated layouts
(`activemail:install`, `--haml`, `--slim`) render that partial and the `_head`
and `_footer` partials: regenerate yours or add the `<title>`. The partial reads
`message`, so it only renders inside a mailer view.

## Quality

New built-in rules flag emails that passed before: `title`, `anchor_href`,
`placeholder`, `unsupported_color`, `text_entities`. Disable any with
`Guard.new(disable: [...])`.

A `NullMail` (a mailer that returned without sending) is now a `declined`
violation, in `Guard`, `render_all`, `assert_email_quality`,
`assert_quality_for_all_previews` and `be_a_valid_email`. List the previews that
decline on purpose:

```ruby
ActiveMail::Quality.configure { |c| c.allow_declined = %w[reminder_mailer#maybe_skipped] }
```

or pass `allow_declined: true` to `Guard#violations`, `Guard#valid?`,
`assert_email_quality` and `be_a_valid_email`.

---

# Upgrading to ActiveMail 2.0

## Gemfile

```ruby
gem 'activemail', '~> 2.0'
```

## Inlining

The delivery interceptor is gone: each email is transpiled and inlined once,
when the mailer renders an inky HTML template.

- Remove `config.register_inline_interceptor` from your initializer.
- If you ran another inliner (premailer-rails) next to ActiveMail with
  `config.inliner = :null`, drop that inliner and the `:null` setting: ActiveMail
  now inlines the whole body, layout included.
- Inliner failures still raise `ActiveMail::Inliner::Error` (now a subclass of
  `ActiveMail::Error`).

## Layouts

Ejected or hand-written layouts must embed the stylesheets with the helper and
drop `stylesheet_link_tag` (Premailer strips it, so it never styled anything):

```erb
<%# before %>
<%= stylesheet_link_tag "emails/emails" %>
<%= activemail_inline_styles %>

<%# after %>
<%= activemail_inline_styles "emails/emails" %>
```

A missing or empty asset now raises `ActiveMail::StylesheetNotFound` instead of
logging a warning; inside a view it surfaces as the `#cause` of
`ActionView::Template::Error`.

## SCSS

The framework uses the Sass module system. Replace `@import` and variables
declared before it with `@use … with (…)`; a variable declared before the
`@use` is no longer read.

```scss
// before
$am-button-secondary-color: #264653;
@import "activemail/activemail";

// after
@use "activemail/activemail" with (
  $am-button-secondary-color: #264653
);
```

- Renamed: `$am-button-color` → `$am-button-primary-color`,
  `$am-info-box-bg` → `$am-info-box-background`.
- Prefer Ruby tokens (`secondary_text`, `secondary_border`, `info_box_*`, …):
  they now reach both the inline styles and the stylesheet, so SCSS overrides of
  the button/info-box variables are rarely needed.
- `$am-breakpoint` defaults to the container width (600px) instead of 596px.

## Buttons

`<button>` and `<cta>` share one rendering, styled inline from the tokens.

- CSS targeting the old markup (`<center>`, `.expander` cell inside
  `.button.expand`) no longer matches; style buttons through tokens.
- A dark-mode override must use `!important` to beat the inline styles.
- A `<button>` without `href` renders its label in a `<span>`.

## Components

- The `<inky>` tag is removed.
- `inner` is an opaque slot: interpolate it exactly once and never parse or
  alter it.
- `IGNORED_ON_PASSTHROUGH`, `combine_attributes`, `pass_through_attributes`,
  `bulletproof_button_table` and `BUTTON_PADDING` are removed. Use
  `root_attributes(node, classes:, layout_style:)` and override the private
  `consumed_attributes` to list the attributes your component reads; a
  component whose root is a `TABLE_RESET` table inherits from
  `ActiveMail::Components::TableComponent`.
- A component must output `inner` exactly once (or have no children):
  otherwise `ActiveMail::Error` is raised instead of silently dropping content.
  Self-closing `<h-line/>`/`<spacer/>` are not valid HTML4 and swallow their
  following siblings; write `<h-line></h-line>`.
- `id`, `aria-*`, `data-*` and other attributes now pass through on every
  built-in component. On tables carrying `TABLE_RESET`, the component's
  `role="presentation"` wins over the author's `role`.
- `ActiveMail::Core.new` only takes keywords (`config:`, `components:`,
  `column_count:`, `container_width:`). For plain transpilation prefer the
  memoized `ActiveMail.configuration.core`.
- Integer settings (`column_count`, `container_width`) raise `TypeError` for a
  non-Integer and `ArgumentError` for a non-positive value. Numeric attributes
  are parsed in strict base 10.

## Quality

- `output_dir` must be relative, inside `Rails.root` (symlinks resolved), and
  neither `.` nor contain `..`. `render_all` marks it with an
  `.activemail_previews` file and refuses to clean an existing, non-empty
  directory without that marker: empty your previous output directory once.
- `PreviewRenderer.render` is removed.
- `RenderAll.new(root:, config:)` replaces `output_root:`.
- Rendered files and failures carry the locale when it differs from the
  default (`welcome.fr.html`, `preview#email [fr]`).
- `Guard#violations` and `assert_email_quality` accept a `Mail::Message` (HTML
  plus message rules) or an HTML string. New built-in rules may flag existing
  emails: `translation_missing`, `translation_missing_text`, `single_root`,
  `html_part_present`, `text_part_present`, `text_part_plain`. Disable any with
  `Guard.new(disable: [...])`.
- Host-specific checks move to `Guard.new(rules: [Quality::Rule.html(...)])`.
