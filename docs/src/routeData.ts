import { defineRouteMiddleware } from "@astrojs/starlight/route-data";

const RAILS = [
  { label: "Overview", href: "/rails/overview/" },
  { label: "Client mode", href: "/rails/client-mode/" },
  { label: "Frontend", href: "/rails/frontend/" },
  { label: "Backend", href: "/rails/backend/" },
  { label: "Deployment", href: "/rails/deployment/" },
  { label: "Observability", href: "/rails/observability/" },
  { label: "Developers", href: "/rails/developers/" },
  { label: "Examples", href: "/rails/examples/" },
];

const link = (entry: { label: string; href: string }, current: string) => ({
  type: "link" as const,
  label: entry.label,
  href: entry.href,
  isCurrent: entry.href === current,
  badge: undefined,
  attrs: {},
});

export const onRequest = defineRouteMiddleware((context) => {
  const path = context.url.pathname.endsWith("/") ? context.url.pathname : `${context.url.pathname}/`;
  const at = RAILS.findIndex((entry) => entry.href === path);
  if (at < 0 && path !== "/rails/") return;

  const route = context.locals.starlightRoute;
  route.siteTitleHref = "/rails/";
  if (at < 0) return;

  route.sidebar = [
    { type: "group", label: "Rails", entries: RAILS.map((entry) => link(entry, path)), collapsed: false, badge: undefined },
    { type: "link", label: "All docs", href: "/", isCurrent: false, badge: undefined, attrs: {} },
  ];
  route.pagination = {
    prev: at > 0 ? link(RAILS[at - 1], path) : undefined,
    next: at < RAILS.length - 1 ? link(RAILS[at + 1], path) : undefined,
  };
});
