import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import starlightLinksValidator from 'starlight-links-validator';

export default defineConfig({
  site: 'https://circuitry.maranix.in',
  integrations: [
    starlight({
      title: 'Circuitry',
      description:
        'A DAG-based dependency injection library for Dart 3.14+ and Flutter. Wire services in plain Dart, run async startup in parallel waves, and dispose in reverse order.',
      logo: {
        src: './src/assets/logo.svg',
        alt: 'Circuitry',
      },
      favicon: '/logo.svg',
      social: [
        {
          icon: 'github',
          label: 'GitHub',
          href: 'https://github.com/maranix/circuitry',
        },
      ],
      editLink: {
        baseUrl: 'https://github.com/maranix/circuitry/edit/main/website/',
      },
      customCss: [
        '@fontsource-variable/inter',
        '@fontsource-variable/jetbrains-mono',
        './src/styles/custom.css',
      ],
      expressiveCode: {
        themes: ['github-dark-default', 'github-light'],
        styleOverrides: {
          borderRadius: '0.625rem',
          borderWidth: '1px',
          codeFontFamily: "'JetBrains Mono Variable', 'JetBrains Mono', ui-monospace, monospace",
          codeFontSize: '0.84rem',
          codeLineHeight: '1.62',
          frames: {
            frameBoxShadowCssValue: 'none',
          },
        },
      },
      head: [
        {
          tag: 'meta',
          attrs: {
            name: 'color-scheme',
            content: 'light dark',
          },
        },
        {
          tag: 'meta',
          attrs: {
            property: 'og:image',
            content: 'https://circuitry.maranix.in/og-architecture.png',
          },
        },
      ],
      plugins: [
        starlightLinksValidator({
          errorOnRelativeLinks: false,
        }),
      ],
      sidebar: [
        {
          label: 'Start Here',
          items: [
            { label: 'Getting Started', slug: 'getting-started' },
            { label: 'Core Concepts', slug: 'concepts' },
            { label: 'Architecture & Lifecycle', slug: 'architecture' },
          ],
        },
        {
          label: 'Guides',
          items: [
            { label: 'Pure Dart Guide', slug: 'guides/pure-dart' },
            { label: 'Flutter Integration', slug: 'guides/flutter' },
            { label: 'Error Handling & Rollback', slug: 'guides/error-handling' },
            { label: 'Introspection & Export', slug: 'guides/introspection' },
            { label: 'Testing & Overrides', slug: 'guides/testing' },
            { label: "DOs & Don'ts", slug: 'guides/dos-and-donts' },
          ],
        },
        {
          label: 'Tooling',
          items: [
            {
              label: 'Analyzer Plugin',
              slug: 'tooling/analyzer-plugin',
              badge: { text: '4 rules', variant: 'default' },
            },
            {
              label: 'DevTools Extension',
              slug: 'tooling/devtools',
              badge: { text: 'Opt-in', variant: 'default' },
            },
          ],
        },
        {
          label: 'Examples',
          items: [
            { label: 'Examples Overview', slug: 'examples' },
            {
              label: 'Pure Dart Examples',
              items: [{ autogenerate: { directory: 'examples/dart' } }],
            },
            {
              label: 'Flutter Examples',
              items: [{ autogenerate: { directory: 'examples/flutter' } }],
            },
          ],
        },
        {
          label: 'Reference',
          items: [
            { label: 'Benchmarks', slug: 'reference/benchmarks' },
            { label: 'API Cheat Sheet', slug: 'reference/api' },
            { label: 'Packages & Versions', slug: 'reference/packages' },
          ],
        },
      ],
      credits: false,
    }),
  ],
});
