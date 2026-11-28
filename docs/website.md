# Website

The landing page is plain HTML/CSS in `site/`, published through GitHub Pages at
**https://herdr-core-bar.lohmann.io/**. It does not change the app's release hosting or
Sparkle update feed.

## Local checks and preview

```sh
python3 -m unittest discover -s scripts -p 'test_check_site.py'
output="$(mktemp -d)"
bash scripts/build-site.sh "$output"
python3 -m http.server 8000 --bind 127.0.0.1 --directory "$output"
```

Open `http://127.0.0.1:8000`. Stop the preview server when finished. The staging directory
contains only the website and selected existing screenshots from `docs/images/`.
Reuse that empty-directory build flow when checking a change; do not publish the entire
repository.

If available, lint the workflow with `actionlint .github/workflows/pages.yml` and the
build script with `shellcheck scripts/build-site.sh scripts/lib/common.sh`. Keep the site's requirements,
installation command, and product claims aligned with the README.

## GitHub Pages and custom domain

1. In personal GitHub **Settings → Pages**, verify `lohmann.io` or
   `herdr-core-bar.lohmann.io` using GitHub's generated DNS TXT record. Keep this record.
2. In this repository's **Settings → Pages**, choose **GitHub Actions** as the source.
   Set the custom domain to `herdr-core-bar.lohmann.io` before pointing DNS at GitHub.
3. At the DNS provider, add the specific CNAME `herdr-core-bar.lohmann.io` pointing to
   `olohmann.github.io`, without a repository path. Do not create wildcard records or
   change unrelated DNS records.
4. Publish approved website changes on `main`. `.github/workflows/pages.yml` validates
   pull requests, but only `main` can deploy. Configure the `github-pages` environment
   to allow deployments from `main` only.
5. Once the certificate is ready, enable **Enforce HTTPS**. Confirm the custom domain,
   screenshots, CSS, `/robots.txt`, and `/sitemap.xml` work over HTTPS. Check that HTTP
   and the default `olohmann.github.io/herdr-core-bar/` URL redirect to the custom site.
6. Only after those checks, set the repository's website field to the custom URL and add
   a link near the top of the README.

Custom Actions publishing uses the repository's Pages custom-domain setting. A tracked
`CNAME` file is ignored and is not needed. DNS, certificate, or domain conflicts must be
resolved before calling the website published.

## Search-engine verification and submission

Add the new site to Google Search Console and Bing Webmaster Tools. Scope properties to
`https://herdr-core-bar.lohmann.io/` unless deliberately verifying a broader domain.

Use the verification methods offered by each service. For HTML-tag verification, paste
the real tags into `site/index.html` inside `<head>`:

- Google's tag has the name `google-site-verification`.
- Bing's tag has the name `msvalidate.01`.

Do not invent verification values. Publish the tags and keep them in future deployments.
DNS verification is another option when offered; keep the generated DNS records.
Verification tags are public ownership proofs, not account credentials. Never publish
API keys or authentication tokens.

Submit `https://herdr-core-bar.lohmann.io/sitemap.xml`, inspect the canonical landing-page
URL, and request indexing using the owner accounts. These tools cannot be used to control
the GitHub repository page: owning a repository does not mean owning `github.com`.

Check indexing status and relevant query impressions in the webmaster tools. A missing
public search result is not conclusive evidence of non-indexing. Neither a sitemap nor
an indexing request guarantees search inclusion or a particular ranking.

## Relevant promotion

Link the site from an existing personal or project website. Consider asking Herdr
maintainers for a companion-project link, and submitting to genuinely relevant macOS
or coding-agent directories that accept independent projects. Follow their submission
rules and retain the independent-project disclaimer.

GitHub repository discovery primarily depends on accurate names, descriptions, and
topics; README text is also searchable with `in:readme`. Avoid repetitive keywords,
unrelated topics, fabricated ratings, or automated indexing-request loops.
