# ActiveMail

**Opinionated, plug & play responsive email for Rails.** ActiveMail turns simple,
semantic tags into the bulletproof table markup email clients require, and ships a
batteries-included layer on top — a themeable SCSS framework, dark mode, design
tokens, automatic CSS inlining, generators, and test-time quality guards — so a
responsive, accessible email renders **out of the box**, with every default
overridable.

Not affiliated with Rails core.

Write this:

```html
<container>
  <row>
    <columns large="6">Left</columns>
    <columns large="6">Right</columns>
  </row>
</container>
```

and ActiveMail produces a fluid-hybrid, Outlook-safe table layout with MSO ghost
tables, `role="presentation"` on every table, and inline styles — markup that
renders consistently from Apple Mail to Outlook (Word engine) to Gmail mobile.

## Features

- **Semantic markup** → bulletproof tables (`<container>`, `<row>`, `<columns>`,
  `<button>`, `<menu>`, `<callout>`, `<spacer>`, …), with an extensible
  open/closed component registry.
- **Design tokens** as the single Ruby source of truth, bridged to SCSS.
- **Themeable SCSS framework** with built-in **dark mode** (`prefers-color-scheme`
  + Outlook `[data-ogsc]`).
- **Automatic CSS inlining** via a pluggable adapter (premailer by default, or
  your own).
- **Generators** to install, eject views/styles, and scaffold components.
- **Opt-in quality layer**: a Guard (size, `role`, `alt`, `lang`, `title`, links, placeholders), preview
  renderer, Minitest assertions + RSpec matcher, and a `render_all` rake task.

## Installation

```ruby
# Gemfile
gem 'activemail', '~> 3.0'
```

```bash
bundle install
bin/rails g activemail:install
```

The generator drops a commented initializer, a mailer layout, and wires the
framework stylesheet. It works zero-config; customize only what you want.

Name a mailer view `welcome.html.inky` (or compose with another engine:
`welcome.html.inky-erb`, `.inky-slim`, `.inky-haml`) and it is transpiled on
render. Each email is transpiled and its CSS inlined exactly once, when the
mailer renders it (view and layout together).

## Configuration

```ruby
# config/initializers/activemail.rb
ActiveMail.configure do |config|
  config.template_engine  = :erb   # underlying engine for `.html.inky` (default :erb)
  config.column_count     = 12     # grid columns (default 12)
  config.container_width  = 600    # px width of <container> + MSO ghost table (default 600)
  config.on_parse_error   = :warn  # :ignore, :warn or :raise (default :warn)

  # CSS inliner: :premailer (default), :null, or a custom
  # ActiveMail::Inliner::Base subclass/instance.
  config.inliner = :premailer

  # Design tokens (see below).
  config.tokens.color :primary, '#2a9d8f'
end

# Custom components (see "Custom components"). Rails reloads them: an initializer
# can only refer to them inside `to_prepare`.
Rails.application.config.to_prepare do
  ActiveMail.configuration.register_component 'divider', Divider
end
```

`on_parse_error` surfaces HTML the parser had to repair (unclosed/mismatched
tags, broken attributes) instead of silently sending a different email than
intended. `:warn` logs via `Rails.logger` when available (else `$stderr`); use
`:raise` in CI/staging to fail the build on malformed templates. Registered
component tags never trigger it. The parser knows HTML4 — HTML5-only tags
(`<section>`, …) are reported as unknown; register them as components or use
`:ignore`.

## Design tokens

Tokens are the single source of truth. Declare them **once in Ruby**; ActiveMail
bridges them to SCSS automatically (`$am-color-primary`, `$am-font-body`,
`$am-spacing-md`, …) so a component's inline color always matches the stylesheet.

```ruby
config.tokens.color   :primary,   '#2a9d8f'
config.tokens.color   :secondary, '#264653'
config.tokens.font    :heading,   'Georgia, serif'
config.tokens.font    :outlook,   'Georgia, serif' # Outlook for Windows: one font for all the text
config.tokens.spacing :lg,        '32px'

ActiveMail.tokens.color(:primary) # => "#2a9d8f"
```

Defaults are neutral (a calm teal `primary`, near-black `text`, white
`background`, …) and fully overridable. Optional tokens fall back to a base
token: `primary_text`/`secondary_text` → `button_text`, `primary_border`/
`secondary_border` → none, `info_box_background`/`_border`/`_text` →
`background`/`border`/`text`. Ruby components and the stylesheet read the same
resolved values. Under Sprockets the SCSS bridge is a preprocessed partial,
ejected with the others; under Propshaft run `rake activemail:tokens:export` to
materialize a static `app/assets/stylesheets/_activemail_tokens.scss`.

## Styling

The framework stylesheet lives at `activemail/activemail` and is themed entirely
by tokens — no hard-coded brand colors. It includes a fluid-hybrid grid, component
hooks (`.button`, `.cta`, `.callout`, `.spacer`, …), utilities, and dark mode.

Override at three levels, cheapest first:

1. **Tokens** (Ruby) — covers most theming. Any framework variable can also be
   configured from your own stylesheet with the Sass module system:

   ```scss
   // app/assets/stylesheets/emails/emails.scss
   @use "activemail/activemail" with (
     $am-dark-link: #8ecae6,
     $am-breakpoint: 640px
   );
   ```

   What ActiveMail writes in the HTML before Sass runs is the exception, set it in
   Ruby: `config.container_width`, `config.column_count`, the spacings, the
   `outlook` font, and the `body` font, colours, borders and radius of the buttons
   (in Sass, `$am-button-*` only changes their dark mode).

2. **`bin/rails g activemail:styles`** — eject the SCSS partials into your app to
   edit them; your copies shadow the gem's.
3. **`bin/rails g activemail:views`** — eject the default layout + partials
   (`app/views/layouts/activemail/*`); a same-named file in your app wins by
   Rails path precedence. Put your logo/header/footer here — those are the app's
   identity, not the gem's.

### Dark mode

On by default: a `<style>` block keys off `prefers-color-scheme: dark` (Apple
Mail) and Outlook's `[data-ogsc]`, with surfaces derived from your tokens. Wrap
your own rules in the `am-dark` mixin to cover both, or set
`$am-dark-enabled: false` for a light-only email: it then declares
`color-scheme: light only`, which keeps the Gmail apps from recolouring it.

```scss
@use "activemail/activemail" as am;

@include am.am-dark {
  .panel { background-color: am.$am-dark-panel !important; }
}
```

The mixin can also be included inside one of your rules.

Write the dark rules of a single view in `content_for(:head)`: Gmail ignores a
`<style>` in the body, and the email declares dark support only from its stylesheets
and `content_for(:head)`.

### Text and background

Several clients (Outlook for macOS, La Poste, SFR, the Yahoo and AOL apps) drop
`<body>` and its style. The document repeats the text color on a `<div class="body">`
just below; the page background is not repeated: set it on a `<wrapper>` if the email
needs it.

## Layouts

`layouts/activemail/_document` is the whole document around your content: metas,
`<title>` (the message subject unless `title` is given), styles, Outlook font and
settings, preheader. The default and generated layouts wrap it, and so can yours:

```erb
<%# app/views/layouts/mailer.html.inky-erb %>
<%= render layout: "layouts/activemail/document", locals: { stylesheets: ["emails/emails"] } do %>
  <container><%= yield %></container>
<% end %>
```

`content_for(:preheader)` sets the inbox preview text and `content_for(:head)`
adds to the `<head>`. A layout that writes its own document can render
`layouts/activemail/document_head` and call `activemail_preheader(text)` first in
its `<body>`.

## CSS inlining

Some email clients (La Poste, SFR, Gmail in a phone browser or with a non-Google
account) strip `<style>`, so critical CSS must be inlined. When a mailer renders an inky HTML template, ActiveMail transpiles the
whole body (view + layout) and runs the configured inliner once. Text parts,
attachments and non-ActiveMail emails are never touched; your `<style>`
enhancement block (media queries, dark mode) is preserved. With Premailer the
parsed framework CSS is cached per stylesheet, so it is parsed once, not once per
email.

Premailer does not keep every at-rule of a `<style>`: it empties `@keyframes`,
`@supports`, `@layer` and `@container`, drops `@import`, and applies to every screen
the rules that follow an `@media` nested in another one. Put the first five in a
`<style data-premailer="ignore">`, which is delivered as written, and do not nest
`@media`: Outlook.com ignores it anyway.

Premailer removes every `<script>`, JSON-LD included: write
[Gmail markup](https://developers.google.com/workspace/gmail/markup/getting-started)
as Microdata, which is delivered as written.

The layout embeds the compiled stylesheets with `activemail_inline_styles`
(Sprockets or Propshaft); pass your own on top of the framework's:

```erb
<%= activemail_inline_styles %>                  <%# framework only %>
<%= activemail_inline_styles "emails/emails" %>  <%# your stylesheet @use-ing the framework %>
```

A missing or empty asset raises `ActiveMail::StylesheetNotFound`: an email is
never sent unstyled. An inliner failure raises `ActiveMail::Inliner::Error`
(the adapter's exception is kept as `#cause`).

```ruby
config.inliner = :premailer   # default, hard dependency
config.inliner = :null        # opt out: nothing is inlined
config.inliner = MyInliner.new # any ActiveMail::Inliner::Base
```

## Components

Every built-in tag and its rendered output. Tables omit
`border/cellpadding/cellspacing/role` below for brevity — they are always present.

### `<container>`

Fluid-hybrid wrapper, capped at `container_width`, wrapped in an MSO ghost table.

```html
<container>...</container>
```

```html
<!--[if mso]><table role="presentation" align="center" width="600">...<![endif]-->
<table class="container" align="center" style="width:100%;max-width:600px;margin:0 auto;">
  <tbody><tr><td>...</td></tr></tbody>
</table>
<!--[if mso]></td></tr></table><![endif]-->
```

### `<row>` / `<columns>`

Each column is an inline-block `<div>` capped in pixels, so it stacks on a phone
even without media queries; ghost cells restore the grid in Outlook. Your
`class`, `style` and attributes go to the content cell.

```html
<row>
  <columns large="8" valign="middle">Text</columns>
  <columns small="4">Side</columns>
</row>
```

- `large="N"`: width out of `column_count`. Columns without `large` or
  `small` share the rest of their line; past `column_count`, columns wrap to a new line.
- `small="N"`: width on phones, full width by default. Without `large`, it is the
  width on desktop too.
- `valign`: `top` (default), `middle` or `bottom`, applied in Outlook too.
- A `<row>` also takes your own `<td>` cells; `<columns>` beside them share one cell.
  Write those `<td>` outside `<raw>`: inside one, the columns drop below.
- `<row class="collapse">`: no gutters.

A nested grid is sized against the room left by its column, `<callout>` or
`<info-box>`. The gutters come from the spacing tokens: `sm` on each side of a
column, `container_gutter` on the outer edges of the row
(`config.tokens.spacing :container_gutter, '0px'` for edge-to-edge columns). They
are inlined from single-class selectors, so a class of yours overrides them; on
phones, the gutters of stacked columns need `!important`. These two tokens, and
`md`, must be in `px`, and not negative. The room is computed from the tokens alone:
if a class or a `style` of yours gives the element around a nested grid a wider
horizontal padding, the nested columns stack on desktop. Change the token instead.

### `<button>`

Bulletproof button styled inline from the tokens (`Tokens#button_style`): the
padding lives on the `<a>` so the whole control is clickable (mirrored on the
cell with `mso-padding-alt` for Outlook), the fill and radius sit on the cell
only, and a variant border sits on the cell as well. `class="secondary"` selects the secondary variant;
`expand` makes it full width; without `href` the label renders as a `<span>`. The
padding comes from the `button_y` and `button_x` spacing tokens. In an author
`style`, `background`, `border`, `border-radius` and `box-shadow` go to the cell, the
rest to the link, and the `padding` shorthand to both. Outlook for Windows ignores
`padding-left` and the like, which only reach the link: write all sides in `padding`. In dark mode the stylesheet repaints the fill
and the label: override them by class in `am-dark`.

```html
<button href="#" class="secondary">Go</button>
```

```html
<table class="secondary button button-secondary"><tbody><tr><td>
  <table><tbody><tr>
    <td style="background-color:#264653;border-radius:4px;mso-padding-alt:12px 24px;">
      <a href="#" style="display:inline-block;text-decoration:none;padding:12px 24px;font-family:-apple-system, …, sans-serif;line-height:1.25;color:#ffffff;font-weight:bold;">Go</a>
    </td>
  </tr></tbody></table>
</td></tr></tbody></table>
```

### `<menu>` / `<item>`

```html
<menu><item href="#">Home</item></menu>
```

### `<callout>`

```html
<callout class="primary">Note</callout>
```

A padded panel; `class` and `style` go to its cell (`.callout-inner`).

### `<spacer>`

`mso-line-height-rule:exactly` keeps Outlook from inflating the gap. Supports
`size`, and `size-sm` or `size-lg` to change it on phones or desktop: without `size`, the
other one shows no gap. Outlook for Windows gets the desktop one.

Do not put a `size-sm` or `size-lg` spacer inside your own `<!--[if !mso]><!-->` block: its
markup holds such comments too, and they cannot be nested. Use `size` there.

```html
<spacer size="16"></spacer>
```

### `<block-grid>`

```html
<block-grid up="2"><td>One</td><td>Two</td></block-grid>
```

One line of `up` cells of equal width: write the `<td>` yourself. `<columns>` keep
their own widths there; use a `<row>` for them.

### `<wrapper>`, `<h-line>`, `<center>`

- `<wrapper class="header">` → `<table class="header wrapper" align="center" style="width:100%;">` with a `.wrapper-inner` cell.
- `<h-line>` → a full-width single-cell table drawn as a 1px rule in the `border` color.
- `<center>` renders a `<center align="center" class="float-center">` and adds `align="center"` and `.float-center` to its direct children, and `.float-center` alone to nested menu items.

### `<raw>`

Anything between `<raw>` and `</raw>` is passed through untouched (multi-line
supported), including through the layout; only the blanks that would part two
`<columns>` are removed. Raw blocks cannot be nested.

```html
<raw><% liquid_or_mso_conditional %></raw>
```

A template tag between two `<columns>` (`{% if %}`, `{{#if}}`) must be in a `<raw>`:
bare, it is text that ends the line, and the columns stack.

Outlook gets one table per line of columns, sized before a condition is evaluated:
around a `<columns>`, keep the condition in a `<row>` that holds only columns; to
choose between two contents, put it inside a single `<columns>`. A loop around a
`<columns>` works the same way, as long as the columns it prints fit on one line. A
table for Outlook only (`<!--[if mso]>`) that is under a condition goes outside the
`<row>`.

### Token-driven built-ins: `<cta>` and `<info-box>`

Brand-neutral, token-styled components, registered by default.

```html
<cta href="https://example.com">Go</cta>
<cta href="#" class="secondary">Also go</cta>
```

`<cta>` renders exactly like `<button>` with a `cta` class; it raises if `href`
is missing. `<info-box>` is a callout with a left border, styled by the stylesheet
from the `info_box_*` tokens; `class` and `style` go to its cell (`.info-box-inner`).

Every component keeps the author's `class` and `style` (merged, never
duplicated) and passes `id`, `aria-*`, `data-*` and other attributes through to
its root element, or to the content cell of `<columns>` and the link of a button.

## Custom components

Register your own tag with a class that inherits from
`ActiveMail::Components::Base` and implements `#transform(node, inner)`. You get
the matched Nokogiri node (read its attributes) and `inner`, an opaque slot
standing for the already-transformed children: interpolate it exactly once where
the children belong, never parse or alter it (dropping or duplicating it raises
`ActiveMail::Error`). Return the replacement markup string. The generator scaffolds one:

```bash
bin/rails g activemail:component Divider
```

The generator namespaces the class as `Components::Divider` (under
`app/mailers/components/`); registering by tag, the namespace is yours to choose.
A minimal hand-written equivalent:

```ruby
class Divider < ActiveMail::Components::TableComponent
  def transform(node, inner)
    %(<table#{root_attributes(node, classes: 'divider', layout_style: 'width:100%;')} #{TABLE_RESET}><tbody><tr><td>#{inner}</td></tr></tbody></table>)
  end
end
```

Register it in `config/initializers/activemail.rb`, inside a `to_prepare` block (see
"Configuration").

`root_attributes` emits the merged `class`, the merged `style` and every
pass-through attribute; override `consumed_attributes` to list the attributes
your component reads itself (they are not passed through). `TableComponent`
already consumes the `TABLE_RESET` attributes (`role`, `border`, …) of a layout
table root; inherit from `Base` for any other root element. Other helpers:
`class?`, `escape_attr`, `column_count`, `container_width`.

A component that pads its children overrides `horizontal_inset` with the pixels it
takes (a `Rational`, left and right together), so that a grid nested in it still
fits.

Per-instance overrides (including replacing a built-in tag) are also possible:

```ruby
ActiveMail::Core.new(components: { 'button' => MyButton }).transpile(source)
```

## Generators

| Generator | Purpose |
|---|---|
| `activemail:install` | Initializer + mailer layout + stylesheet wiring (works zero-config). `--haml` / `--slim` supported. |
| `activemail:views` | Eject the default layout + partials for customization. |
| `activemail:styles` | Eject the SCSS framework partials for customization. |
| `activemail:component NAME` | Scaffold a component class + print its register snippet. |

## Testing & quality

An **opt-in** layer (never loaded by `require 'activemail'`). Require it from your
test suite.

```ruby
# Minitest — require the assertions module explicitly:
require 'activemail/quality/minitest'

class MailerTest < ActiveSupport::TestCase
  include ActiveMail::Quality::Minitest

  test 'welcome email is sound' do
    assert_email_quality(WelcomeMailer.welcome(user)) # a message, or an HTML string
  end
end

class EmailPreviewsTest < ActiveSupport::TestCase
  include ActiveMail::Quality::Minitest

  assert_quality_for_all_previews # one test per preview email and locale
end
```

```ruby
# RSpec — require the matcher (registers be_a_valid_email when RSpec is loaded):
require 'activemail/quality/rspec'

expect(rendered_html).to be_a_valid_email
```

The Guard checks byte size (Gmail clips ~102 KB), the size of the `<style>` blocks
(past 16,384 characters in total, Gmail drops the block that passes the limit and
every one after it, `max_style_chars`), a `}}` in them
(Outlook.com and the Outlook apps drop what follows), parse errors, `role="presentation"` on every
table except data tables with a `th[scope]`, `alt` and a numeric `width` on every
image, `lang` on full
documents, a single `<html>`/`<body>`, missing translations, a non-blank
`<title>`, an `href` on every link, unresolved `{{placeholders}}`, colors
that clients drop from a `style` attribute (`unsupported_color`: `rgba()`,
`#RRGGBBAA`, `rgb()` with spaces or `%`, `hsl()`, `hwb()`, `lab()`, `lch()`, `oklab()`,
`oklch()`, `color()`, `color-mix()`, `light-dark()`, `var()`, and `cross-fade()`), CSS in a `<style>` block
that Gmail cannot parse and drops with the whole block (`gmail_syntax`: modern
color notations, `:is()`, `:where()`, `:not(.a, .b)`, `[href$=".pdf" i]`, `@media (width >= 500px)`, `!IMPORTANT` in capitals,
unbalanced braces), and — given a
message — a plain text part free of HTML entities. A mailer that declines to
send (`NullMail`) is a violation unless it is listed in `allow_declined`
(`assert_email_quality(mail, allow_declined: true)` or
`be_a_valid_email(allow_declined: true)` for one call). Built-in rules can be
disabled and your own added; a single email can also be exempt from a rule
(`assert_email_quality(html, skip: %i[img_alt])`, `be_a_valid_email(skip: …)`, or
`rule_exemptions` below) while every other rule still applies to it. A name the
guard does not know raises an `ArgumentError` before any preview renders; a
disabled rule is a known name.

```ruby
signature = ActiveMail::Quality::Rule.html(:single_signature) do |doc, _html|
  'signature rendered twice' if doc.css('.signature').size > 1
end

ActiveMail::Quality.configure do |c|
  c.required_previews = %w[welcome_mailer#welcome]
  c.allow_declined = %w[reminder_mailer#maybe_skipped] # previews allowed to return a NullMail
  c.rule_exemptions = {                      # a preview name covers all its emails
    'legacy_mailer' => %i[img_alt],
    'welcome_mailer#welcome' => %i[single_signature]
  }
  c.guard = ActiveMail::Quality::Guard.new(max_bytes: 90_000, disable: %i[img_alt], rules: [signature])
  c.locales = %i[fr en]                      # or ->(preview) { [...] }; each preview gets params[:locale]
  c.formats = %i[html text]
  c.around_each = lambda do |_preview, _email, _locale, &render|
    ActiveRecord::Base.transaction { render.call; raise ActiveRecord::Rollback } # previews leave no data behind
  end
  c.output_filters = [[/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/, '<uuid>']] # applied to written files only
  c.output_dir = 'tmp/email_previews'        # relative, inside Rails.root
end
```

`Rule.html` blocks receive the parsed document and the raw HTML; `Rule.message`
blocks receive the `Mail::Message`. Return `nil`, a message or an array of
messages.

`rake activemail:emails:render_all` renders every ActionMailer preview (each
locale and format) to `output_dir` for visual diffing and fails on any guard
violation among `required_previews`. It only replaces its own `.html`/`.txt`
files.

## Email-client compatibility policy

| Client | What it does | What ActiveMail relies on |
|---|---|---|
| Outlook for Windows (Word) | No media queries, `max-width` or `border-radius` | Ghost tables, `mso-*`, `bgcolor`; square corners |
| Outlook.com, Outlook apps | Drops CSS after `}}`, recolours in dark mode; Outlook.com breaks chained classes (`.a.b`) | `adjacent_braces` rule, `[data-ogsc]` rules, single-class selectors in media queries |
| Gmail | Drops the `<style>` block that passes 16,384 characters in total and every one after it, any block with a syntax it cannot parse, and all of them in a phone browser or for non-Google accounts; clips near 102 KB | Inlined styles, `head_style_size`, `gmail_syntax` and `max_bytes` rules |
| Apple Mail | Restyles detected dates and phone numbers | Reset rule, `color-scheme` |
| Yahoo, AOL | [Turn `height` into `min-height`](https://www.caniemail.com/features/css-height/) (tested in 2019) | Give an `<img>` a `width` without a `height`: with both, it is distorted on a phone |
| Orange | Removes `box-sizing`, `border-radius` and `role`, ignores `!important` | Widths that need none of them; columns stack at their desktop width on a phone |
| La Poste, SFR | Drop `<style>` | Inlined styles: columns stack at their desktop width on a phone |

When writing an email:

- Keep essential content out of `show-for-large` and `hide-for-large`. Clients
  without media queries, and Orange, show the phone version. In Orange, `hide-for-large`
  only works on what renders as a `<table>`, `<tr>`, `<td>`, `<th>`, `<div>` or `<p>`:
  anything else, such as a heading or a `<center>`, disappears. Outlook for Windows may show both
  versions: it does not hide the tables nested in a hidden element, nor an `<img>` that
  carries the class itself.
- In a media query or a dark rule, never chain classes: write `.danger table td`,
  not `.button.danger table td`.
- Give images a `width` attribute and an `alt`; use hexadecimal colours.
- Mark up real data tables with `<th scope="col">`.

The grid is measured in headless Chrome, including without `<style>`, with
Orange's removals and with Outlook.com's class renaming. Outlook for Windows has
no automated test.

## Programmatic use

```ruby
ActiveMail.configuration.core.transpile('<container><row><columns>Hi</columns></row></container>')
ActiveMail::Pipeline.call(source) # transpile + inline
ActiveMail::Core.new(column_count: 24, container_width: 480).transpile(source)
```

## Development

```bash
bundle install
bundle exec rake test            # minitest
bundle exec rake test:rendering  # needs Chrome or Chromium (or CHROME_BIN)
bundle exec rubocop
bundle exec srb tc               # Sorbet
```

## License

MIT. See [`LICENSE.txt`](LICENSE.txt), which retains the original ZURB copyright.
