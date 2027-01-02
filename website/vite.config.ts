import { defineConfig } from 'vite-plus';

export default defineConfig({
  fmt: {
    printWidth: 100,
    tabWidth: 2,
    singleQuote: true,
    semi: true,
    ignorePatterns: ['dist/**', '.astro/**', 'node_modules/**', 'src/content/docs/**/*.mdx'],
  },
  lint: {
    ignorePatterns: ['dist/**', '.astro/**', 'node_modules/**'],
  },
});
