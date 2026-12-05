import { defineConfig } from 'vitepress'

// https://vitepress.dev/reference/site-config
export default defineConfig({
  title: "SuperState",
  description: "A hierarchical state machine for Roblox (Luau).",
  base: '/SuperState/',
  themeConfig: {
    // https://vitepress.dev/reference/default-theme-config
    nav: [
      { text: 'Home', link: '/' },
      { text: 'About', link: '/introduction/about' },
      { text: 'Guide', link: '/guide/getting-started' }
    ],

    sidebar: [
      {
        text: 'Introduction',
        items: [
          { text: 'About', link: '/introduction/about' }
        ]
      },
      {
        text: 'Guide',
        items: [
          { text: 'Getting started', link: '/guide/getting-started' },
          { text: 'Typing', link: '/guide/typing' }
        ]
      }
    ],

    socialLinks: [
      { icon: 'github', link: 'https://github.com/iDemandSky/SuperState' }
    ]
  }
})
