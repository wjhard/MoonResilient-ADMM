import { readFileSync } from 'node:fs'
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

const notices = {
  name: 'runtime-notices',
  generateBundle() {
    const packages = ['vue', '@lucide/vue', '@fontsource-variable/inter', '@fontsource/ibm-plex-mono']
    const source = packages
      .map((pkg) => pkg + '\n\n' + readFileSync('node_modules/' + pkg + '/LICENSE', 'utf8'))
      .join('\n\n')
    this.emitFile({ type: 'asset', fileName: 'THIRD_PARTY_NOTICES.txt', source })
  },
}

export default defineConfig({
  plugins: [vue(), notices],
  base: './',
  build: { assetsInlineLimit: 256 * 1024 },
})
