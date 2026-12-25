    (async function () {
      const status = document.getElementById('android-status')
      const ready = document.getElementById('android-ready')
      const unavailable = document.getElementById('android-unavailable')
      try {
        const response = await fetch('https://api.github.com/repos/River-Ways/fabric/releases?per_page=20', {
          headers: { Accept: 'application/vnd.github+json' },
          cache: 'no-store',
        })
        if (!response.ok) throw new Error('No public release metadata')
        const releases = await response.json()
        const release = releases.find((candidate) => {
          const assets = Array.isArray(candidate.assets) ? candidate.assets : []
          const hasApk = assets.some((asset) => asset.name === 'avenize-android.apk' && asset.size > 0)
          const hasChecksum = assets.some((asset) => asset.name === 'avenize-android.apk.sha256' && asset.size > 0)
          const notes = candidate.body || ''
          return hasApk && hasChecksum
            && /APK SHA-256:\s*[a-f0-9]{64}/i.test(notes)
            && /Signer certificate SHA-256:\s*[a-f0-9]{64}/i.test(notes)
        })
        if (!release) throw new Error('No signed Android release with verified metadata was found')
        const assets = Array.isArray(release.assets) ? release.assets : []
        const apk = assets.find((asset) => asset.name === 'avenize-android.apk' && asset.size > 0)
        const checksum = assets.find((asset) => asset.name === 'avenize-android.apk.sha256' && asset.size > 0)
        const notes = release.body || ''
        const apkHash = notes.match(/APK SHA-256:\s*([a-f0-9]{64})/i)
        const signerHash = notes.match(/Signer certificate SHA-256:\s*([a-f0-9]{64})/i)
        if (!apk || !checksum || !apkHash || !signerHash) throw new Error('Release is missing verified APK metadata')

        document.getElementById('release-version').textContent = release.tag_name || 'Latest'
        document.getElementById('apk-sha').textContent = apkHash[1].toUpperCase()
        document.getElementById('signer-sha').textContent = signerHash[1].toUpperCase()
        document.getElementById('apk-download').href = apk.browser_download_url
        document.getElementById('apk-checksum').href = checksum.browser_download_url
        status.textContent = 'Official signed Android release found.'
        ready.hidden = false
      } catch (_) {
        status.textContent = 'Direct APK download is not available yet.'
        unavailable.hidden = false
      }
    })()
