# frozen_string_literal: true

# A miniature wiki export with one of everything the cleaner rewrites, inside
# the navbar and sidebar layout of the gwtc template that the styles target.
module WikiHtml
  DOCUMENT = <<~HTML
    <html>
    <head>
    <title>Wiki</title>
    </head>
    <body class="html-doc">
    <div class="navbar navbar-default navbar-fixed-top">
    <div class="container">
    <div class="navbar-header">
    <button type="button" class="navbar-toggle collapsed" data-toggle="collapse" data-target="#navbar" aria-expanded="false" aria-controls="navbar"></button>
    <a class="navbar-brand doc-title" href="#page-top">Wiki</a>
    </div>
    <div id="navbar" class="navbar-collapse collapse"></div>
    </div>
    </div>
    <div id="documentation-container" class="container">
    <div class="row">
    <div class="col-md-3">
    <div class="nav-container">
    <div class="nav-inner" id="scroll-spy"><span class="toc">Contents</span></div>
    </div>
    </div>
    <div class="col-md-9">
    <p class="page" id="Home"></p><h1>Home</h1>
    <!-- generated-by: bin/wiki-gen -->
    <h1 id="home">Home</h1>
    <blockquote>
    <p>[!NOTE]
    <strong>Generated page</strong> — do not edit.</p>
    </blockquote>
    <blockquote>
    <p>[!CAUTION]
    Mind the gap.</p>
    </blockquote>
    <blockquote>
    <p>An ordinary quote.</p>
    </blockquote>
    <pre class="hljs"><span class="hljs-symbol">flowchart</span> LR
        A --&gt; B</pre>
    <pre class="hljs">---
    config:
      theme: 'base'
    title: Deploy
    ---
    flowchart TD
        X --&gt; Y</pre>
    <pre class="hljs">---
    name: skill-name
    ---</pre>
    <pre class="hljs">puts "hello"</pre>
    </div>
    </div>
    </div>
    </body>
    </html>
  HTML
end
