const within = (node, tag) =>
  (node.children ?? []).flatMap((child) => (child.tagName === tag ? [child] : within(child, tag)));

export const tableLabels = {
  name: "masks:table-labels",
  element: {
    filter: ["table"],
    visit(table, context) {
      const labels = within(table, "th").map((cell) => context.textContent(cell).trim());

      for (const row of within(table, "tr")) {
        within(row, "td").forEach((cell, index) => {
          if (labels[index]) context.setProperty(cell, "data-label", labels[index]);
        });
      }
    },
  },
};

export const labelledTables = {
  name: "masks:labelled-tables",
  hooks: {
    "astro:config:setup"({ config }) {
      config.markdown.processor.options.hastPlugins.push(tableLabels);
    },
  },
};
