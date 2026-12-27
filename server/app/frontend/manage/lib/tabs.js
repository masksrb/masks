export function showCurrent(nav) {
  const show = () =>
    nav
      .querySelector(".settings-tab-on")
      ?.scrollIntoView({ block: "nearest", inline: "center" });

  show();

  const watching = new MutationObserver(show);
  watching.observe(nav, {
    attributes: true,
    attributeFilter: ["class"],
    subtree: true,
  });

  return { destroy: () => watching.disconnect() };
}
