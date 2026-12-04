---
color_mode_support:
- light
- dark
design_direction: clean_mobile_fintech
document: DESIGN.md
document_type: mobile_ui_ux_design_system
font_archive: Open_Sans,Outfit.zip
language: en
platforms:
- ios
- android
- responsive_mobile_web
reference_image: Screenshot 2026-11-12 200626.png
reference_palette: palette.svg
schema_version: 1.0.0
status: normative
strict_rules:
  allowed_brand_colors:
    primary: "#76C457"
    secondary: "#2A7C13"
  body_font: Open Sans
  forbidden_gradient_families:
  - blue-purple
  - indigo-violet
  - neon-cyber
  - unrelated_hue_gradients
  headings_font: Outfit
  zero_decorative_unicode_pictographs: true
  zero_emoji: true
units:
  android_density: dp
  base: px
  ios_density: pt
  rem_base: 16px
  spacing_base: 4px
---

# Mobile UI/UX Design System

> Normative implementation reference for AI UI/UX agents. MUST, MUST
> NOT, SHOULD, SHOULD NOT, and MAY are requirement keywords. If a
> generated screen conflicts with a MUST or MUST NOT rule, the strict
> rule takes priority over visual preference.

## Global implementation contract

``` yaml
design_system:
  name: "Leaf Mobile"
  version: "1.0.0"
  approach: "mobile-first"
  reference_mood: "calm, clear, modern, trustworthy, lightweight"
  brand:
    primary: "#76C457"
    secondary: "#2A7C13"
  typography:
    heading: "Outfit"
    body: "Open Sans"
  icon_policy:
    source: "monochrome vector SVG"
    emoji_allowed: false
  gradients:
    blue_purple_allowed: false
    indigo_violet_allowed: false
    neon_cyber_allowed: false
  breakpoints:
    compact: "0-359px"
    standard: "360-399px"
    large_mobile: "400-599px"
    tablet: "600-899px"
    desktop: "900px+"
  default_mobile_content_width: "100%"
  default_mobile_horizontal_padding: "16px"
```

### Agent execution rules

1.  Treat this file as the single source of truth for visual decisions.
2.  Apply tokens before creating individual screens or components.
3.  Build for a 360px-wide mobile viewport first, then scale upward.
4.  Use the exact font family assignment in Section 3. Do not substitute
    one family for the other.
5.  Use only the green brand palette and the neutral/status tokens
    defined here. Do not introduce unrelated accent colors.
6.  Use semantic SVG icons. Never use emoji, emoticons, dingbats, or
    decorative pictographs as UI content.
7.  Do not use blue-purple, indigo-violet, or neon-cyber gradients in
    any UI layer.
8.  Prefer native platform behavior and accessible controls over
    decorative effects.
9.  Keep all primary actions visible and reachable without horizontal
    scrolling.
10. When a value is not defined, choose the simplest option consistent
    with this system and document the new token before reusing it.

------------------------------------------------------------------------

## 1. Design Principles

### 1.1 Product mood

``` yaml
mood:
  primary: "clean"
  secondary: "friendly"
  tertiary: "trustworthy"
  supporting:
    - "calm"
    - "organized"
    - "approachable"
    - "efficient"
    - "financially_clear"
```

The interface MUST feel like a modern personal finance or digital
banking application. It SHOULD use a restrained green identity, light
neutral surfaces, clear information grouping, and compact but
comfortable layouts.

### 1.2 Mobile-first philosophy

-   Design and validate at 360 x 800px before larger viewports.
-   Use a single-column content flow by default.
-   Keep core tasks reachable with one hand where practical.
-   Use fixed bottom navigation only for top-level destinations.
-   Avoid desktop-style sidebars, dense multi-column tables, and
    hover-dependent interactions on mobile.
-   Use progressive disclosure for secondary information.
-   Respect safe areas and the on-screen keyboard.
-   Allow content to scroll vertically; do not force the entire screen
    into a fixed-height canvas.

### 1.3 Visual hierarchy

1.  Screen title or primary task title.
2.  Main KPI, balance, status, or primary content.
3.  Primary action.
4.  Supporting sections and grouped cards.
5.  Secondary actions and metadata.

Use size, weight, spacing, and surface contrast to establish hierarchy.
Do not rely on color alone.

### 1.4 Intended use cases

-   Account and profile screens.
-   Digital wallet and balance overview.
-   Cards and payment method management.
-   Money transfer and deposit flows.
-   Transaction history and activity feeds.
-   Personal information and account settings.
-   Forms, onboarding, and identity verification.
-   Dashboards with a small number of key metrics.

### 1.5 Layout behavior

-   Default screen layout: vertical stack.
-   Default card layout: vertical content with aligned header, body, and
    optional footer.
-   Use horizontal scrolling only for intentionally browsable
    collections such as payment cards.
-   Do not allow essential instructions, balances, labels, or actions to
    be clipped.
-   Use sentence case for interface copy. Avoid unnecessary all-caps
    labels.

------------------------------------------------------------------------

## 2. Color System

### 2.1 Brand colors

  -------------------------------------------------------------------------------
  Token                           Hex                     Intended use
  ------------------------------- ----------------------- -----------------------
  `brand.primary`                 `#76C457`               Primary action fill,
                                                          selected states, brand
                                                          highlights

  `brand.secondary`               `#2A7C13`               Dark brand action,
                                                          emphasis, accessible
                                                          green text

  `brand.primary_tint`            `#EFF8E9`               Soft green backgrounds
                                                          in light mode

  `brand.primary_tint_dark`       `#1C3017`               Soft green backgrounds
                                                          in dark mode

  `brand.primary_border`          `#B8DFA4`               Light mode green
                                                          borders

  `brand.secondary_border_dark`   `#477D36`               Dark mode green borders
  -------------------------------------------------------------------------------

The supplied palette also contains white, blue, and yellow samples.
White is retained as a neutral surface. The blue and yellow samples MUST
NOT be used as brand accents because this specification restricts the
brand identity to green and neutral colors. Semantic status colors are
defined separately below.

### 2.2 Light mode palette

``` yaml
light:
  background:
    canvas: "#F5F7F4"
    app: "#F5F7F4"
    elevated: "#FFFFFF"
    sunken: "#EEF1EC"
    overlay: "#172014"
  surface:
    primary: "#FFFFFF"
    secondary: "#F1F3F0"
    tertiary: "#E8ECE6"
    selected: "#EFF8E9"
    disabled: "#E9ECE7"
  border:
    subtle: "#E6EAE3"
    default: "#D7DED3"
    strong: "#AEB9A8"
    focus: "#2A7C13"
  text:
    primary: "#172014"
    secondary: "#4C5549"
    tertiary: "#70796D"
    inverse: "#FFFFFF"
    disabled: "#92998F"
    link: "#2A7C13"
  brand:
    primary: "#76C457"
    secondary: "#2A7C13"
    on_primary: "#172014"
    on_secondary: "#FFFFFF"
    primary_tint: "#EFF8E9"
```

### 2.3 Dark mode palette

``` yaml
dark:
  background:
    canvas: "#10140F"
    app: "#10140F"
    elevated: "#1A2118"
    sunken: "#0B0F0A"
    overlay: "#000000"
  surface:
    primary: "#1A2118"
    secondary: "#222B20"
    tertiary: "#2B3528"
    selected: "#263D20"
    disabled: "#252B23"
  border:
    subtle: "#2B3428"
    default: "#3B4737"
    strong: "#64735D"
    focus: "#76C457"
  text:
    primary: "#F4F7F1"
    secondary: "#C2CCBC"
    tertiary: "#98A392"
    inverse: "#172014"
    disabled: "#74806E"
    link: "#A4DE88"
  brand:
    primary: "#76C457"
    secondary: "#2A7C13"
    on_primary: "#172014"
    on_secondary: "#FFFFFF"
    primary_tint: "#1C3017"
```

### 2.4 Semantic status colors

Status colors MUST be used only for their semantic purpose. They MUST
NOT become additional brand colors or decorative accents.

  --------------------------------------------------------------------------
  Role           Light          Light          Dark           Dark
                 foreground     background     foreground     background
  -------------- -------------- -------------- -------------- --------------
  Success        `#216B2B`      `#EAF6E8`      `#A7DFA5`      `#1C3520`

  Warning        `#795000`      `#FFF4D6`      `#F2D28A`      `#3A2D14`

  Error          `#A52B2B`      `#FCEAEA`      `#FFAAAA`      `#3B1D1D`

  Info           `#315B46`      `#EAF2EC`      `#B8D6C2`      `#1D3025`
  --------------------------------------------------------------------------

Info uses a muted green-neutral treatment rather than blue. Do not
introduce blue information banners.

### 2.5 Contrast-safe pairings

The following pairings are approved:

  Foreground   Background     Approx. contrast Use
  ------------ ------------ ------------------ -------------------------
  `#172014`    `#76C457`                7.62:1 Text on primary green
  `#FFFFFF`    `#2A7C13`                5.26:1 Text on secondary green
  `#172014`    `#FFFFFF`                16.9:1 Primary text on white
  `#F4F7F1`    `#1A2118`                14.5:1 Dark mode primary text
  `#A4DE88`    `#1A2118`                 9.0:1 Dark mode brand links

Contrast values are approximate and based on standard WCAG
relative-luminance calculations. Verify final rendered combinations,
especially text over images, transparency, and disabled states.

**Important:** White text on `#76C457` is NOT approved for normal text.
Use dark text `#172014` on the primary green. White text is approved on
`#2A7C13`.

### 2.6 Color application rules

-   Primary CTA: `#76C457` with `#172014` text.
-   Secondary dark CTA: `#2A7C13` with `#FFFFFF` text.
-   Selected navigation icon: `#2A7C13` in light mode; `#A4DE88` in dark
    mode.
-   Main background: `#F5F7F4` in light mode; `#10140F` in dark mode.
-   Cards: white in light mode; `#1A2118` in dark mode.
-   Never use the primary green as a large paragraph text color.
-   Never use low-contrast gray text on green.
-   Never encode status using color alone; add text and/or an icon.

### 2.7 Gradient restrictions

``` yaml
gradient_policy:
  allowed:
    - "none"
    - "subtle same-hue green tonal transition, only when necessary"
  forbidden:
    - "blue-purple"
    - "indigo-violet"
    - "purple-blue"
    - "neon-cyber"
    - "rainbow"
    - "unrelated multi-hue"
  preferred_background: "solid neutral or solid green token"
```

The default is a solid fill. If a green tonal gradient is used, it MUST
transition only between approved green tokens, remain subtle, and
preserve text contrast.

------------------------------------------------------------------------

## 3. Typography

### 3.1 Font family contract

``` yaml
fonts:
  heading:
    family: "Outfit"
    usage:
      - "screen titles"
      - "section headers"
      - "card headings"
      - "KPI metrics"
      - "large balances"
      - "dialog titles"
  body:
    family: "Open Sans"
    usage:
      - "body copy"
      - "form labels"
      - "input values"
      - "helper text"
      - "navigation labels"
      - "buttons"
      - "captions"
      - "metadata"
```

-   Outfit MUST be used exclusively for headings, screen titles, section
    headers, and KPI metrics.
-   Open Sans MUST be used exclusively for body copy, form inputs,
    labels, navigation, and buttons.
-   Do not mix the families within the same text role.
-   Do not use system font fallbacks as the intended design font when
    the supplied font files can be bundled.
-   Include suitable local font files in the application assets and
    declare `font-display: swap`.

### 3.2 CSS font-face setup

Use the supplied archive `Open_Sans,Outfit.zip`. Prefer the variable
font files when supported. The archive contains
`Outfit/Outfit-VariableFont_wght.ttf` and
`Open_Sans/static/OpenSans-Regular.ttf`, along with static weight files.

``` css
@font-face {
  font-family: "Outfit";
  src: url("/assets/fonts/Outfit-VariableFont_wght.ttf") format("truetype");
  font-style: normal;
  font-weight: 100 900;
  font-display: swap;
}

@font-face {
  font-family: "Open Sans";
  src: url("/assets/fonts/OpenSans-Regular.ttf") format("truetype");
  font-style: normal;
  font-weight: 400;
  font-display: swap;
}

@font-face {
  font-family: "Open Sans";
  src: url("/assets/fonts/OpenSans-Medium.ttf") format("truetype");
  font-style: normal;
  font-weight: 500;
  font-display: swap;
}

@font-face {
  font-family: "Open Sans";
  src: url("/assets/fonts/OpenSans-SemiBold.ttf") format("truetype");
  font-style: normal;
  font-weight: 600;
  font-display: swap;
}

@font-face {
  font-family: "Open Sans";
  src: url("/assets/fonts/OpenSans-Bold.ttf") format("truetype");
  font-style: normal;
  font-weight: 700;
  font-display: swap;
}
```

If font assets are renamed or stored elsewhere, update only the `src`
paths. Keep the family names and role assignments unchanged.

### 3.3 Mobile type scale

All sizes are CSS pixels. Rem values assume a 16px root size.

  Token                    Size         Rem   Weight   Line height   Letter spacing Family
  ---------------------- ------ ----------- -------- ------------- ---------------- -----------
  `type.display`           32px        2rem      700          38px           -0.6px Outfit
  `type.screen_title`      26px    1.625rem      600          32px           -0.4px Outfit
  `type.section_title`     20px     1.25rem      600          26px           -0.2px Outfit
  `type.card_title`        17px   1.0625rem      600          23px                0 Outfit
  `type.kpi`               30px    1.875rem      700          36px           -0.5px Outfit
  `type.body_large`        16px        1rem      400          24px                0 Open Sans
  `type.body`              14px    0.875rem      400          21px                0 Open Sans
  `type.label`             13px   0.8125rem      600          18px            0.1px Open Sans
  `type.caption`           12px     0.75rem      400          17px            0.1px Open Sans
  `type.button`            14px    0.875rem      600          20px            0.1px Open Sans
  `type.navigation`        10px    0.625rem      600          14px            0.1px Open Sans
  `type.input`             16px        1rem      400          24px                0 Open Sans

### 3.4 Readability rules

-   Body text SHOULD be at least 14px; essential form text MUST be at
    least 16px.
-   Captions MUST remain readable and MUST NOT carry essential
    instructions alone.
-   Use a line length of approximately 35--65 characters for long
    explanatory copy.
-   Use sentence case for titles and labels.
-   Use tabular numerals for balances, amounts, and transaction figures
    where available.
-   Do not use Outfit for paragraphs, form labels, navigation, or
    buttons.
-   Do not use Open Sans for headings or KPI metrics.
-   Support system text scaling without clipping or overlapping.

------------------------------------------------------------------------

## 4. Spacing System

### 4.1 Base grid

The base spacing unit is 4px. Primary layout rhythm SHOULD follow an 8px
grid, while 4px increments are allowed for fine alignment.

### 4.2 Spacing tokens

  Token          Value       Rem Typical use
  ------------ ------- --------- ---------------------------
  `space.0`        0px      0rem Reset
  `space.1`        4px   0.25rem Icon-to-label micro gap
  `space.2`        8px    0.5rem Compact internal gap
  `space.3`       12px   0.75rem Label-to-field gap
  `space.4`       16px      1rem Standard screen padding
  `space.5`       20px   1.25rem Card internal spacing
  `space.6`       24px    1.5rem Section gap
  `space.8`       32px      2rem Major group separation
  `space.10`      40px    2.5rem Large section separation
  `space.12`      48px      3rem Screen-level separation
  `space.16`      64px      4rem Large empty-state spacing

### 4.3 Vertical rhythm

-   Screen horizontal padding: 16px on compact and standard phones; 20px
    on large phones.
-   Screen title to first content group: 20--24px.
-   Section-to-section gap: 24px.
-   Card-to-card gap: 12--16px.
-   Label-to-input gap: 6--8px.
-   Input-to-helper/error gap: 4--6px.
-   Icon-to-text gap: 8px.
-   Button-to-button gap: 8--12px.
-   Card internal padding: 16px by default; 20px for prominent dashboard
    cards.

### 4.4 Spacing CSS tokens

``` css
:root {
  --space-0: 0px;
  --space-1: 4px;
  --space-2: 8px;
  --space-3: 12px;
  --space-4: 16px;
  --space-5: 20px;
  --space-6: 24px;
  --space-8: 32px;
  --space-10: 40px;
  --space-12: 48px;
  --space-16: 64px;
}
```

Do not add arbitrary spacing values when an existing token is
appropriate. Use a 4px increment for justified exceptions.

------------------------------------------------------------------------

## 5. Layout & Safe Area

### 5.1 Screen dimensions and containers

``` yaml
layout:
  mobile:
    min_width: "320px"
    design_width: "360px"
    horizontal_padding_compact: "16px"
    horizontal_padding_large: "20px"
    content_width: "100%"
    max_content_width: "560px"
  tablet:
    horizontal_padding: "24px"
    max_content_width: "720px"
  desktop:
    horizontal_padding: "32px"
    max_content_width: "960px"
```

-   Main mobile content MUST use `width: 100%` and
    `box-sizing: border-box`.
-   Mobile screens MUST NOT require horizontal scrolling.
-   On wider screens, center the mobile-oriented content container and
    preserve its readable max-width.
-   A dashboard may use a two-column grid only when the viewport is at
    least 600px and the cards remain readable.

### 5.2 Alignment rules

-   Default content alignment: left.
-   Screen title and back action share a horizontal app-bar row.
-   Card headers use `display: flex`, `align-items: center`, and
    `justify-content: space-between`.
-   KPI values align left unless a specific chart or comparison requires
    otherwise.
-   Form fields fill the available container width.
-   Icon-and-label rows use a fixed icon column of 24px and flexible
    text content.
-   Trailing actions MUST remain aligned to the row's center or
    baseline.
-   Use `min-width: 0` on flexible text containers to prevent overflow.

### 5.3 Safe areas

Use platform safe-area insets for devices with notches, rounded corners,
status bars, and home indicators.

``` css
.app-screen {
  box-sizing: border-box;
  min-height: 100dvh;
  padding-top: env(safe-area-inset-top, 0px);
  padding-left: max(16px, env(safe-area-inset-left, 0px));
  padding-right: max(16px, env(safe-area-inset-right, 0px));
  padding-bottom: calc(16px + env(safe-area-inset-bottom, 0px));
}

.bottom-navigation {
  padding-bottom: max(8px, env(safe-area-inset-bottom, 0px));
}
```

-   iOS MUST respect top, left, right, and bottom safe-area insets.
-   Android MUST account for status bar, navigation mode, and display
    cutouts through the platform window insets.
-   Do not position critical controls behind the home indicator or
    system navigation area.
-   Scrollable content MUST include bottom padding sufficient to clear
    fixed bottom navigation.

### 5.4 Mobile grid and flex rules

-   Default screen: one-column flex stack.
-   Card grids: one column below 600px.
-   Two columns may be used from 600px upward for independent summary
    cards.
-   Avoid fixed widths for text-bearing components.
-   Use `minmax(0, 1fr)` for grid columns where text may wrap.
-   Use `flex-wrap: wrap` for metadata chips when needed; do not shrink
    touch controls below their minimum size.

------------------------------------------------------------------------

## 6. Touch & Interaction

### 6.1 Touch targets

  Platform           Minimum target   Preferred target
  ---------------- ---------------- ------------------
  iOS                     44 x 44pt          48 x 48pt
  Android                 48 x 48dp          48 x 48dp
  Responsive web          44 x 44px          48 x 48px

Visible icons may be 16--24px, but their interactive hit areas MUST meet
the target dimensions.

### 6.2 Interaction states

Every interactive control MUST define:

-   Default.
-   Pressed/active.
-   Focus-visible.
-   Disabled.
-   Loading, when an operation is asynchronous.
-   Selected, where selection applies.
-   Error, where validation applies.

### 6.3 Press feedback

-   Primary buttons SHOULD darken slightly or use a subtle overlay when
    pressed.
-   Use a pressed scale of `0.98` only for buttons and small tappable
    controls.
-   Press feedback duration: 100--160ms.
-   Do not use large bounce or elastic motion for financial actions.
-   Disabled controls MUST have a clear visual state and MUST NOT
    respond to input.
-   Loading actions MUST prevent accidental duplicate submission and
    expose a progress label or accessible status.

### 6.4 Haptic and visual response

-   Native applications MAY use light haptic feedback for successful
    selection or confirmation.
-   Do not use repeated or intense haptics for routine navigation.
-   Provide visible feedback even when haptics are available.
-   Critical success, failure, and submission states MUST be
    communicated in text and accessible announcements.

### 6.5 Gesture rules

-   Use standard platform gestures: tap, scroll, swipe-back where
    supported, and pull-to-refresh only for refreshable content.
-   Do not make swipe the only way to complete, delete, approve, or
    reject an action.
-   Destructive actions MUST require a clear confirmation step.
-   Horizontal card carousels MUST show partial next-card visibility or
    another clear affordance.
-   Avoid gesture conflicts with system back gestures and edge
    navigation.
-   Do not use long-press as the only way to reveal a critical action.

------------------------------------------------------------------------

## 7. Navigation Patterns

### 7.1 Bottom tab bar

Use bottom navigation for 3--5 top-level destinations. The reference
mobile UI uses a five-item bottom bar.

``` yaml
bottom_navigation:
  position: fixed
  height_excluding_safe_area: "64px"
  background_light: "#FFFFFF"
  background_dark: "#1A2118"
  top_border_light: "1px solid #E6EAE3"
  top_border_dark: "1px solid #2B3428"
  item_count: "3-5"
  icon_size: "20px"
  label_size: "10px"
  item_min_touch_target: "48px"
  active_icon_light: "#2A7C13"
  active_icon_dark: "#A4DE88"
  inactive_icon_light: "#92998F"
  inactive_icon_dark: "#98A392"
  active_label_weight: 600
  inactive_label_weight: 400
```

-   Each tab MUST have a monochrome SVG icon and a visible text label.
-   Active state MUST use both icon and label styling, not color alone.
-   Keep labels short and stable.
-   Do not place a primary submit action inside the tab bar.
-   Preserve the current tab state when navigating back from a detail
    screen where appropriate.
-   Add bottom content inset so the last row is not obscured.

### 7.2 Top app bar / stack header

-   Standard height: 56px, excluding safe area.
-   Horizontal padding: 16px.
-   Back button hit area: at least 44 x 44px (48 x 48dp on Android).
-   Screen title: Outfit, 20px, weight 600.
-   Optional trailing action: 44 x 44px minimum hit area.
-   Use a centered title only when it does not conflict with back and
    trailing controls; otherwise align title left.
-   Keep the header visually quiet; do not add decorative gradients.

### 7.3 Modal and bottom sheet

-   Use a bottom sheet for short contextual tasks, filters, and
    lightweight selections.
-   Use a full-screen route for complex forms, multi-step processes, or
    tasks requiring keyboard-heavy input.
-   Sheet corner radius: 24px at top-left and top-right.
-   Sheet horizontal padding: 20px.
-   Include a visible drag handle only when the sheet is draggable.
-   Provide a close button with an accessible label.
-   Tapping outside MAY dismiss non-critical sheets. It MUST NOT
    silently discard unsaved form data.
-   Respect keyboard and safe-area insets.

### 7.4 Screen flow conventions

-   Use one clear primary action per screen.
-   Keep a visible back or close path on secondary screens.
-   Use a step indicator for multi-step onboarding or long forms.
-   Preserve entered data when returning to a previous step.
-   Show confirmation after consequential actions.
-   Do not use a modal to replace a full application screen.
-   Do not create navigation loops or dead-end screens.

------------------------------------------------------------------------

## 8. Components

### 8.1 Buttons

#### Shared button rules

-   Font: Open Sans, 14px, weight 600, line-height 20px.
-   Standard height: 48px.
-   Compact height: 40px; use only for secondary dense contexts.
-   Full-width buttons SHOULD be used for primary mobile form actions.
-   Horizontal padding: 16px minimum.
-   Radius: 14px.
-   Button text MUST remain legible at supported text scaling sizes.
-   Icon-only buttons MUST have an accessible name and a minimum 44px
    hit area.

  Variant       Background    Text        Border
  ------------- ------------- ----------- ---------------------
  Primary       `#76C457`     `#172014`   none
  Secondary     `#2A7C13`     `#FFFFFF`   none
  Outline       transparent   `#2A7C13`   `1px solid #2A7C13`
  Ghost         transparent   `#2A7C13`   none
  Destructive   `#A52B2B`     `#FFFFFF`   none

#### Button dimensions and states

``` yaml
button:
  height: "48px"
  compact_height: "40px"
  radius: "14px"
  horizontal_padding: "16px"
  font_family: "Open Sans"
  font_size: "14px"
  font_weight: 600
  line_height: "20px"
  icon_size: "18px"
  icon_gap: "8px"
  states:
    hover_web: "subtle tonal darkening; no glow"
    pressed: "scale(0.98), 100-160ms"
    focus: "2px solid #2A7C13 with 2px offset in light mode"
    disabled_light: "background #E9ECE7; text #92998F"
    disabled_dark: "background #252B23; text #74806E"
    loading: "retain button width; show progress indicator and status text"
```

Additional rules:

-   Primary button uses `#76C457` with dark text, never white text.
-   Secondary button uses `#2A7C13` with white text.
-   Outline and Ghost buttons MUST retain a visible focus state.
-   Destructive actions MUST NOT be styled as the primary brand action.
-   Do not use a gradient, glow, or neon shadow on any button.
-   Hover states are supplementary; mobile controls MUST work without
    hover.

### 8.2 Containers & Cards

``` yaml
card:
  background_light: "#FFFFFF"
  background_dark: "#1A2118"
  border_light: "1px solid #E6EAE3"
  border_dark: "1px solid #2B3428"
  radius: "20px"
  padding: "16px"
  prominent_padding: "20px"
  header:
    display: "flex"
    align_items: "center"
    justify_content: "space-between"
    gap: "12px"
  body:
    display: "flex"
    flex_direction: "column"
    gap: "12px"
  footer:
    display: "flex"
    align_items: "center"
    justify_content: "space-between"
    gap: "8px"
```

-   Use cards to group related information, not to wrap every individual
    label.
-   Card title: Outfit, 17px, weight 600.
-   Card body: Open Sans, 14px, weight 400.
-   Card header and footer MUST wrap safely on narrow screens.
-   Avoid excessive nested cards.
-   A dashboard balance card MAY use a green-tinted surface, but text
    contrast must remain compliant.
-   Do not use blue-purple gradients, glassmorphism, or neon outlines.

### 8.3 Inputs & Forms

``` yaml
form:
  label:
    placement: "above field"
    font_family: "Open Sans"
    font_size: "13px"
    font_weight: 600
    color_light: "#4C5549"
    color_dark: "#C2CCBC"
    bottom_gap: "8px"
  field:
    height: "52px"
    min_height: "48px"
    horizontal_padding: "14px"
    radius: "12px"
    border_width: "1px"
    background_light: "#FFFFFF"
    background_dark: "#1A2118"
    text_light: "#172014"
    text_dark: "#F4F7F1"
    font_family: "Open Sans"
    font_size: "16px"
  helper:
    font_size: "12px"
    top_gap: "4px"
  validation:
    error: "#A52B2B"
    success: "#216B2B"
    focus: "#2A7C13"
```

#### Input state rules

-   Labels MUST be visible above fields; placeholder text MUST NOT
    replace a label.
-   Default border: `#D7DED3` in light mode and `#3B4737` in dark mode.
-   Focus border: `#2A7C13` in light mode and `#76C457` in dark mode.
-   Focus ring: 2px with a 2px offset or equivalent accessible native
    focus treatment.
-   Error state: use semantic error border and a visible text
    explanation below the field.
-   Success state: use a success indicator and text when confirmation is
    useful.
-   Disabled fields MUST be visibly different and excluded from
    interaction.
-   Input text MUST be at least 16px to avoid unwanted mobile browser
    zoom.
-   Keep field spacing consistent: 16--20px between field groups.
-   Place password visibility controls inside the field's trailing
    action area with a 44px minimum hit target.
-   Do not rely on placeholder-only instructions.
-   Use correct keyboard types, autofill hints, and input modes.

### 8.4 Lists & Rows

``` yaml
list_row:
  min_height: "56px"
  standard_height: "64px"
  horizontal_padding: "12px"
  vertical_padding: "8px"
  leading_icon_box: "24px"
  avatar_size: "40px"
  icon_text_gap: "12px"
  trailing_control_min_target: "44px"
  divider_light: "#E6EAE3"
  divider_dark: "#2B3428"
```

-   Align leading icons and avatars to the vertical center of the row.
-   Use 40px avatars for people or organizations; use 24px vector icons
    for functional categories.
-   Primary row title: Open Sans, 14px, weight 600.
-   Secondary row text: Open Sans, 12px, weight 400.
-   Trailing amounts or status values MUST remain visible and MUST NOT
    collide with titles.
-   Use a 1px divider between related rows when separation is needed.
-   Do not place a divider after the final row unless the container
    design requires it.
-   Rows with navigation MUST provide a visible affordance and an
    accessible label.
-   Ensure the whole row is tappable only when the entire row represents
    one action. Keep independent trailing actions separate.

### 8.5 Badges and status labels

-   Height: 24px.
-   Horizontal padding: 8px.
-   Radius: 8px.
-   Font: Open Sans, 11--12px, weight 600.
-   Use semantic status colors from Section 2.
-   Include readable status text.
-   Do not use decorative symbols or emoji in badges.

### 8.6 Avatars and profile images

-   Common sizes: 32px, 40px, 48px, 64px, 88px.
-   Use circular cropping for personal profile photos.
-   Use a neutral surface fallback with a monochrome SVG person icon.
-   Do not use emoji as a missing-avatar placeholder.
-   Provide meaningful alternative text when the image conveys identity
    or content; use empty alternative text for purely decorative
    imagery.

### 8.7 Empty, loading, and error states

-   Empty state: concise heading, one explanatory sentence, and one
    relevant action if available.
-   Loading state: use restrained skeleton blocks or a small progress
    indicator.
-   Error state: state what happened and the next useful action.
-   Do not use decorative illustrations containing emoji or unrelated
    accent colors.
-   Preserve the same typography, spacing, and surface tokens as the
    rest of the interface.

------------------------------------------------------------------------

## 9. Motion

### 9.1 Motion tokens

  ------------------------------------------------------------------------
  Token                                     Duration Use
  --------------------- ---------------------------- ---------------------
  `motion.fast`                                120ms Press feedback, icon
                                                     state

  `motion.standard`                            200ms Button, tab, and
                                                     small surface
                                                     transitions

  `motion.slow`                                280ms Sheet, modal, and
                                                     larger content
                                                     transitions
  ------------------------------------------------------------------------

### 9.2 Easing curves

``` yaml
easing:
  standard: "cubic-bezier(0.2, 0, 0, 1)"
  enter: "cubic-bezier(0, 0, 0.2, 1)"
  exit: "cubic-bezier(0.4, 0, 1, 1)"
  emphasized: "cubic-bezier(0.2, 0.8, 0.2, 1)"
```

### 9.3 Transition rules

-   Animate only properties that improve feedback or orientation.
-   Preferred properties: `transform`, `opacity`, and carefully selected
    color/border properties.
-   Button press: `transform: scale(0.98)` for 120ms.
-   Tab selection: color and opacity transition for 160--200ms.
-   Bottom sheet entry: translate from `16px` below with opacity from 0
    to 1 over 240--280ms.
-   Modal entry: opacity and small scale from `0.98` to `1` over 200ms.
-   Do not animate layout dimensions when transform or opacity can
    achieve the same effect.
-   Do not use spring bounce for financial confirmations or critical
    actions.
-   Never use `transition: all`.

### 9.4 Reduced motion

``` css
@media (prefers-reduced-motion: reduce) {
  *,
  *::before,
  *::after {
    scroll-behavior: auto !important;
    animation-duration: 0.01ms !important;
    animation-iteration-count: 1 !important;
    transition-duration: 0.01ms !important;
  }
}
```

Respect the operating system's reduced-motion preference. Do not rely on
animation to communicate status or meaning.

------------------------------------------------------------------------

## 10. Elevation & Depth

### 10.1 Surface hierarchy

  ------------------------------------------------------------------------------------
  Level                 Purpose           Light mode              Dark mode
  --------------------- ----------------- ----------------------- --------------------
  `elevation.0`         App canvas        `#F5F7F4`               `#10140F`

  `elevation.1`         Standard card     `#FFFFFF`               `#1A2118`

  `elevation.2`         Raised card /     `#FFFFFF`               `#222B20`
                        menu                                      

  `elevation.3`         Modal / sheet     `#FFFFFF`               `#2B3528`

  `elevation.overlay`   Scrim             `rgba(23,32,20,0.40)`   `rgba(0,0,0,0.60)`
  ------------------------------------------------------------------------------------

### 10.2 Light mode shadows

``` css
:root {
  --shadow-1: 0 1px 3px rgba(23, 32, 20, 0.06);
  --shadow-2: 0 4px 12px rgba(23, 32, 20, 0.08);
  --shadow-3: 0 12px 28px rgba(23, 32, 20, 0.12);
  --shadow-focus: 0 0 0 2px rgba(42, 124, 19, 0.22);
}
```

Use shadows sparingly. A subtle border is often sufficient for standard
cards.

### 10.3 Dark mode elevation

-   Prefer tonal surface changes over large black shadows.
-   Increase surface brightness slightly at each elevation level.
-   Preserve visible borders on raised interactive surfaces.
-   Avoid bright green glows and neon edge effects.
-   Do not use shadows as the only separation between dark surfaces.

### 10.4 Z-index layers

``` yaml
z_index:
  base: 0
  content_sticky: 10
  app_bar: 20
  bottom_navigation: 30
  floating_action: 40
  scrim: 50
  bottom_sheet: 60
  modal: 70
  toast: 80
  system_overlay: 100
```

Do not create arbitrary z-index values. Use this layer scale
consistently.

------------------------------------------------------------------------

## 11. Iconography

### 11.1 Icon style

``` yaml
icons:
  format: "SVG"
  style: "monochrome outline"
  default_stroke_width: "1.75px"
  optical_sizes:
    small: "16px"
    standard: "20px"
    large: "24px"
  stroke_linecap: "round"
  stroke_linejoin: "round"
  fill: "none by default"
  color: "currentColor"
  emoji_allowed: false
```

-   Use a consistent vector icon family throughout the application.
-   Prefer clean outline icons with rounded caps and joins.
-   Use filled variants only for a clearly selected state when the same
    icon family provides them.
-   Icons MUST inherit their color from the parent semantic token unless
    a defined state requires otherwise.
-   Do not mix outline, filled, 3D, and multicolor icon styles.
-   Do not use image glyphs or text characters as substitutes for icons.

### 11.2 Icon sizing

  Context                 Icon size          Hit area
  --------------------- ----------- -----------------
  Inline metadata              16px   Not interactive
  List leading icon            20px      Row hit area
  Bottom navigation            20px      48px minimum
  App bar action           20--24px      44px minimum
  Primary action icon          18px   Button hit area
  Empty state                  24px   Not interactive

### 11.3 Zero-emoji enforcement

The UI MUST NOT contain:

-   Emoji or emoticons.
-   Decorative Unicode pictographs.
-   Emoji used as status indicators, avatars, menu icons, or
    placeholders.
-   Text-based icon substitutes such as decorative arrows or stars when
    an SVG icon is available.

Use a monochrome SVG icon with an accessible label instead. This rule
applies to visible UI, generated copy, placeholder content, sample data,
notifications, and empty states.

------------------------------------------------------------------------

## 12. Accessibility

### 12.1 WCAG AA

-   Target WCAG 2.2 AA for all applicable interface content.
-   Normal text contrast MUST be at least 4.5:1.
-   Large text contrast MUST be at least 3:1.
-   Meaningful UI boundaries and graphical controls MUST meet applicable
    non-text contrast requirements.
-   Focus indicators MUST be visible and must not rely on color alone.
-   Do not use white text on `#76C457` for normal-size text.
-   Use `#172014` on `#76C457`.
-   Use white on `#2A7C13`.
-   Recheck semantic colors against their actual backgrounds before
    release.

### 12.2 Dynamic text scaling

-   Support iOS Dynamic Type and Android font scaling.
-   Do not convert text into images.
-   Allow buttons and cards to grow vertically when text scales.
-   Avoid fixed-height text containers.
-   Do not truncate essential labels, balances, form instructions, or
    error messages.
-   Test at 100%, 125%, 150%, and 200% text scaling where the platform
    supports it.

### 12.3 Screen reader requirements

-   Every input MUST have a programmatic label.
-   Every icon-only control MUST have an accessible name.
-   Decorative icons MUST be hidden from assistive technology.
-   Group related form controls with clear labels and instructions.
-   Announce validation errors and asynchronous results.
-   Expose selected, checked, expanded, disabled, and loading states
    programmatically.
-   Use logical reading and focus order.
-   Do not communicate meaning through color alone.
-   Maintain meaningful headings and landmarks.
-   Ensure touch controls are reachable with assistive technology.

### 12.4 Keyboard and focus

-   Provide a visible keyboard focus indicator.
-   Ensure focus is not hidden behind sticky headers, bottom navigation,
    or modal overlays.
-   Use the correct input type and keyboard for email, numeric, phone,
    and password fields.
-   Preserve visible labels when the virtual keyboard opens.
-   Ensure modal focus is managed and returned to the triggering control
    when dismissed.

### 12.5 Accessible motion and media

-   Respect reduced-motion settings.
-   Provide text alternatives for meaningful images.
-   Do not autoplay motion that distracts from task completion.
-   Avoid flashing content.
-   Never rely on a sound or haptic response as the only feedback.

------------------------------------------------------------------------

## 13. Platform Adaptation

### 13.1 Shared design contract

Both platforms MUST preserve:

-   Brand colors and semantic color meanings.
-   Outfit/Open Sans role assignment.
-   Zero-emoji rule.
-   Green-only brand accent approach.
-   Content hierarchy and component dimensions as closely as platform
    conventions allow.
-   Accessible labels, focus, touch targets, and contrast.
-   Consistent navigation labels and task flow.

### 13.2 iOS adaptations

-   Respect top and bottom safe-area insets, Dynamic Island, and home
    indicator.
-   Use native navigation-stack behavior and edge-swipe back where
    appropriate.
-   Use 44pt minimum touch targets; prefer 48pt for frequently used
    controls.
-   Support Dynamic Type.
-   Use native keyboard and text input behavior.
-   Use platform-standard action sheets for short system-level choices
    when appropriate.
-   Keep bottom tab navigation visually stable and clear.
-   Use subtle haptics only for meaningful confirmations or selections.
-   Avoid drawing controls underneath the home indicator.

### 13.3 Android adaptations

-   Respect status bar, display cutout, gesture navigation, and
    three-button navigation insets.
-   Use 48dp minimum touch targets.
-   Use native back navigation behavior and predictive back support
    where available.
-   Support system font scaling.
-   Use appropriate Android keyboard types and autofill.
-   Use native permission and system selection surfaces where
    appropriate.
-   Ensure bottom navigation clears the system navigation area.
-   Use restrained ripple feedback for touch interactions; keep the
    ripple within the component bounds.
-   Do not assume every Android device has the same navigation mode.

### 13.4 Responsive mobile web adaptations

-   Use CSS safe-area environment variables.
-   Use `100dvh` with a suitable fallback for viewport-height behavior.
-   Keep inputs at 16px or larger to prevent unwanted iOS browser zoom.
-   Use `:focus-visible` for keyboard focus treatment.
-   Do not rely on hover for any core function.
-   Ensure fixed navigation accounts for browser chrome and safe-area
    insets.
-   Support portrait and landscape layouts without clipping controls.
-   Test with virtual keyboard open and closed.

### 13.5 Platform comparison

  -----------------------------------------------------------------------
  Area                    iOS                     Android
  ----------------------- ----------------------- -----------------------
  Minimum touch target    44pt                    48dp

  Text scaling            Dynamic Type            Font scale

  Back behavior           Navigation stack / edge System back /
                          swipe                   predictive back

  Bottom inset            Home indicator safe     Gesture or navigation
                          area                    bar inset

  Feedback                Subtle native haptics   Bounded ripple and
                                                  optional haptics

  System surfaces         Native action sheets    Native dialogs,
                          and pickers             pickers, and permission
                                                  surfaces
  -----------------------------------------------------------------------

Platform conventions MAY change control implementation, but MUST NOT
change the core visual identity or accessibility requirements.

------------------------------------------------------------------------

## 14. Do / Don't

### 14.1 Do

-   DO use `#76C457` as the primary brand color.
-   DO use `#2A7C13` as the secondary brand color.
-   DO use dark text on primary green.
-   DO use white text on secondary green.
-   DO use Outfit only for headings, screen titles, section headers, and
    KPI metrics.
-   DO use Open Sans for body copy, inputs, labels, navigation, and
    buttons.
-   DO use neutral backgrounds and clearly separated white/dark cards.
-   DO follow the 4px base and 8px primary spacing grid.
-   DO keep mobile horizontal padding between 16px and 20px.
-   DO use accessible monochrome SVG icons.
-   DO maintain minimum touch target sizes.
-   DO support safe areas, keyboard behavior, and dynamic text scaling.
-   DO include default, pressed, focus, disabled, loading, and error
    states where relevant.
-   DO verify contrast in both light and dark modes.
-   DO keep the screen hierarchy simple and scannable.

### 14.2 Don't

-   DON'T introduce blue-purple, indigo-violet, or neon-cyber gradients.
-   DON'T use unrelated accent colors for branding or decoration.
-   DON'T use emoji, emoticons, dingbats, or decorative Unicode
    pictographs anywhere in the UI or sample copy.
-   DON'T use Outfit for body paragraphs, labels, inputs, navigation, or
    buttons.
-   DON'T use Open Sans for headings or KPI metrics.
-   DON'T add extra font families without formally revising this system.
-   DON'T use white text on `#76C457` for normal-size text.
-   DON'T use low-contrast text on colored surfaces.
-   DON'T use `transition: all`.
-   DON'T make essential actions dependent on hover, long-press, or
    swipe.
-   DON'T crowd cards with excessive borders, badges, icons, or nested
    containers.
-   DON'T force fixed-height screens that clip content.
-   DON'T place controls behind notches, home indicators, system bars,
    or keyboards.
-   DON'T use tiny touch targets for icon buttons.
-   DON'T use color as the only way to communicate status.
-   DON'T add glow, neon outlines, excessive blur, or decorative glass
    effects.
-   DON'T use horizontal scrolling for the main page content.
-   DON'T use placeholder text as the only field label.
-   DON'T hide validation errors or important instructions.
-   DON'T create multiple competing primary actions in one content area.

### 14.3 Anti-pattern to compliant pattern

  -----------------------------------------------------------------------
  Anti-pattern                        Required correction
  ----------------------------------- -----------------------------------
  Blue-to-purple hero gradient        Solid neutral surface or subtle
                                      approved green tone

  Emoji used for a menu item          Monochrome SVG icon with accessible
                                      label

  Outfit used for every text element  Outfit for heading roles; Open Sans
                                      for body roles

  White label on primary green        Dark `#172014` label on `#76C457`

  32px icon-only tap area             44px minimum web/iOS or 48dp
                                      Android hit area

  Dense card with no internal spacing 16--20px padding and 8--12px
                                      internal gaps

  `transition: all 300ms`             Explicit transition properties and
                                      approved duration

  Fixed content height                Flexible content with vertical
                                      scrolling

  Placeholder-only form field         Persistent visible label above
                                      field

  Color-only error indicator          Error color plus text explanation
                                      and accessible announcement
  -----------------------------------------------------------------------

### 14.4 Final agent validation checklist

Before delivering any screen or UI implementation, verify:

``` yaml
validation:
  structure:
    exactly_14_sections: true
    section_order_preserved: true
  branding:
    primary_color: "#76C457"
    secondary_color: "#2A7C13"
    no_blue_purple_gradient: true
    no_unapproved_brand_accent: true
  typography:
    headings_use_outfit: true
    body_and_controls_use_open_sans: true
    no_unapproved_font_family: true
  iconography:
    svg_icons_only: true
    emoji_count: 0
    decorative_unicode_pictographs_count: 0
  layout:
    mobile_first: true
    no_horizontal_page_overflow: true
    safe_area_supported: true
    touch_targets_compliant: true
  accessibility:
    wcag_aa_contrast_checked: true
    labels_and_accessible_names_present: true
    dynamic_text_scaling_supported: true
    reduced_motion_supported: true
  css:
    no_transition_all: true
    spacing_tokens_used: true
    semantic_color_tokens_used: true
```

A screen MUST NOT be considered complete until all applicable checks
pass. If a check cannot be verified, report it as unresolved rather than
assuming compliance.

------------------------------------------------------------------------

## Implementation note

This document defines visual and interaction behavior; it does not
define business logic, API contracts, authentication rules, payment
processing, or data persistence. Those concerns MUST be specified
separately. The screenshot is a visual reference for mobile hierarchy
and card organization, not permission to copy unrelated brand marks,
personal data, or third-party assets.
