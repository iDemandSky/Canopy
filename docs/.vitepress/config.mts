import { defineConfig } from 'vitepress'

// https://vitepress.dev/reference/site-config
export default defineConfig({
  title: "Canopy",
  description: "A hierarchical state machine for Roblox (Luau).",
  base: '/Canopy/',
  head: [['link', { rel: 'icon', type: 'image/svg+xml', href: '/Canopy/logo-light.svg' }]],
  themeConfig: {
    // https://vitepress.dev/reference/default-theme-config
    logo: { light: '/logo-light.svg', dark: '/logo-dark.svg' },
    nav: [
      { text: 'Home', link: '/' },
      { text: 'About', link: '/introduction/about' },
      { text: 'Guide', link: '/guide/getting-started' }
    ],

    sidebar: [
      {
        text: 'Introduction',
        items: [
          { text: 'About', link: '/introduction/about' },
          { text: 'Why Canopy', link: '/introduction/why' },
          { text: 'Performance', link: '/introduction/performance' }
        ]
      },
      {
        text: 'Guide',
        items: [
          { text: 'Getting started', link: '/guide/getting-started' },
          { text: 'Setup', link: '/guide/setup' },
          { text: 'States', link: '/guide/states' },
          { text: 'Machines', link: '/guide/machines' },
          { text: 'Trees', link: '/guide/trees' },
          { text: 'History', link: '/guide/history' },
          { text: 'Groups', link: '/guide/groups' },
          { text: 'Parallel regions', link: '/guide/parallel' },
          { text: 'Actors', link: '/guide/actors' }
        ]
      },
      {
        text: 'Types',
        items: [
          { text: 'Typing', link: '/types/typing' },
          { text: 'State types', link: '/types/states' },
          { text: 'Machine types', link: '/types/machines' },
          { text: 'History types', link: '/types/history' }
        ]
      },
      {
        text: 'Versions',
        items: [
          { text: 'Migration', link: '/versions/migration' }
        ]
      },
      {
        text: 'Examples',
        items: [
          { text: 'Character', link: '/examples/character' },
          { text: 'Enemy AI', link: '/examples/enemy-ai' },
          { text: 'Combo', link: '/examples/combo' },
          { text: 'Recipes', link: '/examples/recipes' }
        ]
      },
    ],

    socialLinks: [
      { icon: 'github', link: 'https://github.com/iDemandSky/Canopy' }
    ]
  }
})
