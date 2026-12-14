import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["error"]

  async submit(event) {
    event.preventDefault()

    const form = this.element
    const buttons = Array.from(form.querySelectorAll("[type=submit]"))

    this.clear()
    buttons.forEach((button) => (button.disabled = true))

    try {
      const response = await fetch(form.action, {
        method: form.method.toUpperCase() || "POST",
        body: new FormData(form),
        credentials: "same-origin",
        headers: { Accept: "application/json", "X-Requested-With": "XMLHttpRequest" },
      })
      const body = await response.json().catch(() => ({}))

      if (response.ok && body.redirect) {
        window.location.assign(body.redirect)
        return
      }

      this.show(body.errors || { base: ["Signup failed. Try again."] })
    } finally {
      buttons.forEach((button) => (button.disabled = false))
    }
  }

  show(errors) {
    let focused = false

    for (const [field, messages] of Object.entries(errors)) {
      const target = this.errorTargets.find((element) => element.dataset.field === field)
      const input = this.element.querySelector(`[name$="[${field}]"]`)

      if (target) target.textContent = messages.join(" ")
      if (input) {
        input.setAttribute("aria-invalid", "true")
        if (!focused) {
          input.focus()
          focused = true
        }
      }
    }
  }

  clear() {
    this.errorTargets.forEach((element) => (element.textContent = ""))
    this.element.querySelectorAll("[aria-invalid]").forEach((input) => input.removeAttribute("aria-invalid"))
  }
}
