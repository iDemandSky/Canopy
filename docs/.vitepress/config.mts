import { defineConfig } from 'vitepress'

// https://vitepress.dev/reference/site-config
export default defineConfig({
  title: "SuperState",
  description: "A hierarchical state machine for Roblox (Luau).",
  base: '/SuperState/',
  head: [['link', { rel: 'icon', type: 'image/svg+xml', href: '/SuperState/favicon.svg' }]],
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
          { text: 'Why SuperState', link: '/introduction/why' }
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
          { text: 'Performance', link: '/guide/performance' },
          { text: 'Typing', link: '/guide/typing' }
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
      { icon: 'github', link: 'https://github.com/iDemandSky/SuperState' }
    ]
  }
})
