import { defineRouteMiddleware } from "@astrojs/starlight/route-data";
import { RAILS, RAILS_HOME, railsIndex } from "./rails";

const link = (entry?: { label: string; href: string }) =>
  entry && {
    type: "link" as const,
    label: entry.label,
    href: entry.href,
    isCurrent: false,
    badge: undefined,
    attrs: {},
  };

export const onRequest = defineRouteMiddleware((context) => {
  const at = railsIndex(context.url.pathname);
  if (at < 0) return;

  const route = context.locals.starlightRoute;
  route.siteTitleHref = RAILS_HOME;
  route.hasSidebar = false;
  if (at === 0) return;

  route.pagination = { prev: link(RAILS[at - 1]), next: link(RAILS[at + 1]) };
});
