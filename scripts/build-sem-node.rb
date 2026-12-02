# Mesmo processo do build.mjs, para Macs sem Node: compila o JSX de
# src/index.html com o binario do esbuild e escreve o index.html da raiz.
#
#   ruby scripts/build-sem-node.rb /caminho/do/esbuild
#
# O binario do esbuild vem do pacote oficial @esbuild/darwin-arm64 (npm).
require 'open3'
esb = ARGV[0] or abort 'uso: ruby scripts/build-sem-node.rb /caminho/do/esbuild'
root = File.expand_path('..', __dir__)
html = File.read(File.join(root, 'src/index.html'), encoding: 'UTF-8')
open_tag = '<script type="text/babel" data-type="module" data-presets="react">'
i = html.index(open_tag) or abort 'bloco JSX nao encontrado'
s = i + open_tag.length
e = html.index('</script>', s) or abort 'bloco JSX sem fechamento'
jsx = html[s...e]
out, err, st = Open3.capture3(esb, '--loader=jsx', '--jsx=transform', '--format=esm', '--target=es2020',
  '--minify', '--legal-comments=none', '--sourcefile=app.jsx', stdin_data: jsx)
abort err unless st.success?
warn err unless err.strip.empty?
abort 'compilado contem </script>' if out.include?('</script>')
res = html[0...i] + "<script type=\"module\">\n" + out + "\n  </script>" + html[(e + 9)..-1]
babel = %r{[ \t]*<script src="https://unpkg\.com/@babel/standalone[^"]*"></script>\n?}
abort 'tag do babel nao encontrada' unless res =~ babel
res = res.sub(babel, '')
banner = "<!-- GERADO por `npm run build` a partir de src/index.html. NAO EDITE AQUI: edite src/index.html. -->\n"
res = res.sub(/\A(<!DOCTYPE html>\n?)/i) { $1 + banner }
File.write(File.join(root, 'index.html'), res)
puts "index.html: #{res.bytesize / 1024} KB (JSX #{jsx.bytesize / 1024} KB -> JS #{out.bytesize / 1024} KB)"
