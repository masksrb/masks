export const RAILS_HOME = "/rails/";

export const RAILS = [
  { label: "Quickstart", href: RAILS_HOME },
  { label: "Overview", href: "/rails/overview/" },
  { label: "Configuration", href: "/rails/configuration/" },
  { label: "Seeds", href: "/rails/seeds/" },
  { label: "Client mode", href: "/rails/client-mode/" },
  { label: "Frontend", href: "/rails/frontend/" },
  { label: "Backend", href: "/rails/backend/" },
  { label: "Deployment", href: "/rails/deployment/" },
  { label: "Observability", href: "/rails/observability/" },
  { label: "Developers", href: "/rails/developers/" },
  { label: "Examples", href: "/rails/examples/" },
];

const withSlash = (path: string) => (path.endsWith("/") ? path : `${path}/`);

export const railsIndex = (path: string) => RAILS.findIndex((entry) => entry.href === withSlash(path));

export const OVERVIEW_MOVED = {
  "#the-generator": "/rails/configuration/#the-generator",
  "#next-steps": "/rails/configuration/#files-it-writes",
  "#configuration": "/rails/configuration/#settings",
  "#seeds": "/rails/seeds/",
  "#clients-and-policies": "/rails/seeds/#policies",
};
