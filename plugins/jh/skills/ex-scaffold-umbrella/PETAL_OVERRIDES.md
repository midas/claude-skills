# Petal Components CSS Overrides

Add these overrides to the bottom of `assets/css/app.css` after all imports. They establish a flat design system with visible borders, consistent padding, and usable defaults that Petal Components lacks out of the box.

## Design principles

- **Flat design**: no box-shadows on form controls
- **Visible borders**: `1px solid var(--color-gray-300)` on all inputs and selects
- **Consistent padding**: `0.625rem 0.75rem` for comfortable touch targets
- **Pointer cursors**: all clickable elements show pointer cursor
- **Distinct table headers**: slightly darker background than row hover state

## CSS to add

```css
/* --- Petal Component Overrides: Flat Design Form Controls --- */

/* Override Petal label color */
.pc-label {
  color: var(--color-gray-600) !important;
}

/* Override Petal text inputs for flat design with comfortable padding */
.pc-text-input {
  padding: 0.625rem 0.75rem !important;
  border: 1px solid var(--color-gray-300) !important;
  box-shadow: none !important;
}

/* Override Petal date input to match text inputs */
.pc-date-input {
  padding: 0.625rem 0.75rem !important;
  border: 1px solid var(--color-gray-300) !important;
  box-shadow: none !important;
}

/* Lighten date input placeholder text (shown before a date is selected) */
.pc-date-input:not(:valid),
.pc-date-input[value=""] {
  color: var(--color-gray-400) !important;
}

.pc-date-input::-webkit-datetime-edit-text,
.pc-date-input::-webkit-datetime-edit-month-field,
.pc-date-input::-webkit-datetime-edit-day-field,
.pc-date-input::-webkit-datetime-edit-year-field {
  color: inherit;
}

/* Ensure bare date/datetime inputs (not using Petal's pc-date-input) get horizontal padding */
input[type="date"],
input[type="datetime-local"] {
  padding-left: 0.625rem !important;
  padding-right: 0.625rem !important;
}

/* Base select styling: visible border, flat design, custom caret */
select {
  appearance: none !important;
  -webkit-appearance: none !important;
  border: 1px solid var(--color-gray-300) !important;
  border-radius: 0.375rem;
  box-shadow: none !important;
  padding-left: 0.625rem !important;
  padding-right: 2.5rem !important;
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20' fill='%236b7280'%3E%3Cpath fill-rule='evenodd' d='M5.23 7.21a.75.75 0 011.06.02L10 11.168l3.71-3.938a.75.75 0 111.08 1.04l-4.25 4.5a.75.75 0 01-1.08 0l-4.25-4.5a.75.75 0 01.02-1.06z' clip-rule='evenodd'/%3E%3C/svg%3E") !important;
  background-repeat: no-repeat !important;
  background-position: right 0.4rem center !important;
  background-size: 1.25rem !important;
}

/* All clickable elements should show pointer cursor */
button, [role="button"] {
  cursor: pointer;
}

/* Ensure dropdown menu items show pointer cursor */
.pc-dropdown__menu-item {
  cursor: pointer !important;
}

/* Darken table header so it's distinct from row hover (bg-slate-50) */
.pc-table__th {
  background-color: var(--color-slate-100) !important;
}
```

## Notes

- The `select` override applies globally to all `<select>` elements, not just Petal's `pc-select` class, ensuring consistent styling even for bare HTML selects in forms.
- The custom SVG caret on selects uses gray-500 (`#6b7280`) fill for a subtle, professional look.
- Date input placeholder styling uses `:not(:valid)` and `[value=""]` selectors to catch both empty and unset states across browsers.
