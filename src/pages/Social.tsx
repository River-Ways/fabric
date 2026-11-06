import { formatNumber, formatDateTime } from '../lib/format'
import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { ListSkeleton } from '../components/Skeleton'
import EntitlementGate from '../components/EntitlementGate'
import { Globe, Camera, Calendar, BarChart3, Palette, Send, Image, Eye, Heart, MessageCircle, Share2 } from 'lucide-react'

type SocialPost = {
  id: string
  platform: 'instagram' | 'linkedin' | 'facebook' | 'twitter' | 'tiktok'
  content: string
  image_url: string | null
  scheduled_at: string | null
  published_at: string | null
  status: 'draft' | 'scheduled' | 'publishing' | 'published' | 'failed' | 'review_required'
  publish_error: string | null
  likes_count: number
  comments_count: number
  shares_count: number
  impressions_count: number
  reach_count: number
  created_at: string
}

type SocialConnection = {
  id: string
  platform: string
  account_name: string | null
  account_username: string | null
  connected: boolean
}

type SocialMetrics = {
  platform: string
  followers_count: number
  engagement_count: number
  posts_count: number
  impressions_count: number
  reach_count: number
}

type BrandAsset = {
  id: string
  name: string
  asset_type: string
  file_url: string | null
  color_hex: string | null
}

const PLATFORMS = [
  { id: 'instagram', name: 'Instagram', icon: Camera, color: 'bg-[var(--av-danger-soft)]500' },
  { id: 'linkedin', name: 'LinkedIn', icon: Globe, color: 'bg-blue-600' },
  { id: 'facebook', name: 'Facebook', icon: Globe, color: 'bg-[var(--av-primary-soft)]' },
  { id: 'twitter', name: 'X/Twitter', icon: Globe, color: 'bg-black' },
  { id: 'tiktok', name: 'TikTok', icon: () => <span className="text-lg">🎵</span>, color: 'bg-[var(--av-danger-soft)]600' },
]

export default function Social() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const [activeTab, setActiveTab] = useState<'posts' | 'metrics' | 'branding'>('posts')
  const [loading, setLoading] = useState(true)
  
  // Posts state
  const [posts, setPosts] = useState<SocialPost[]>([])
  const [connections, setConnections] = useState<SocialConnection[]>([])
  const [content, setContent] = useState('')
  const [platform, setPlatform] = useState<SocialPost['platform']>('instagram')
  const [scheduledAt, setScheduledAt] = useState('')
  const [imageUrl, setImageUrl] = useState<string | null>(null)
  const [uploadingMedia, setUploadingMedia] = useState(false)
  const [isScheduled, setIsScheduled] = useState(false)
  
  // Metrics state
  const [metrics, setMetrics] = useState<SocialMetrics[]>([])
  
  // Branding state
  const [brandName, setBrandName] = useState('')
  const [brandTagline, setBrandTagline] = useState('')
  const [primaryColor, setPrimaryColor] = useState('#111111')
  const [secondaryColor, setSecondaryColor] = useState('#111111')
  const [brandAssets, setBrandAssets] = useState<BrandAsset[]>([])

  const load = async () => {
    setLoading(true)
    
    try {
      const [{ data: postsData }, { data: metricsData }, { data: assetsData }, { data: connectionsData }] = await Promise.all([
        supabase.from('social_posts').select('*').order('created_at', { ascending: false }),
        supabase.from('social_metrics').select('*').order('date', { ascending: false }).limit(30),
        supabase.from('brand_assets').select('*').order('created_at'),
        supabase.from('social_integrations').select('id,platform,account_name,account_username,connected').order('platform'),
      ])
      
      if (postsData && postsData.length > 0) {
        setPosts(postsData as SocialPost[])
      } else {
        setPosts([])
      }
      if (metricsData && metricsData.length > 0) {
        setMetrics(metricsData as SocialMetrics[])
      } else {
        setMetrics([])
      }
      setBrandAssets((assetsData as BrandAsset[]) ?? [])
      setConnections((connectionsData as SocialConnection[]) ?? [])
    } catch {
      setPosts([])
      setMetrics([])
    }
    setLoading(false)
  }

  useEffect(() => {
    load()
  }, [])

  useEffect(() => {
    const callbackUrl = new URL(window.location.href)
    const code = callbackUrl.searchParams.get('code')
    const state = callbackUrl.searchParams.get('state')
    const providerError = callbackUrl.searchParams.get('error_description') || callbackUrl.searchParams.get('error')
    if (providerError) {
      callbackUrl.searchParams.delete('error')
      callbackUrl.searchParams.delete('error_description')
      callbackUrl.searchParams.delete('state')
      window.history.replaceState({}, '', callbackUrl.toString())
      showToast('Meta account connection was cancelled or denied.', 'error')
      return
    }
    if (!code || !state) return

    callbackUrl.searchParams.delete('code')
    callbackUrl.searchParams.delete('state')
    callbackUrl.searchParams.delete('auth_type')
    callbackUrl.searchParams.delete('expires_in')
    window.history.replaceState({}, '', callbackUrl.toString())
    supabase.functions.invoke('social-oauth-callback', { body: { code, state } }).then(({ data, error }) => {
      if (error || !data?.connected) {
        showToast(data?.error || 'Could not connect the Meta account.', 'error')
      } else {
        showToast(data.instagram ? 'Facebook and Instagram connected.' : 'Facebook Page connected.', 'success')
      }
      load()
    })
  }, [])

  const createPost = async (publishImmediately = false): Promise<string | null> => {
    if (!content.trim()) {
      showToast('Write something first', 'error')
      return null
    }
    const { data: createdPost, error } = await supabase.from('social_posts').insert({
      business_id: staff?.business_id,
      platform,
      content,
      image_url: imageUrl,
      scheduled_at: !publishImmediately && isScheduled && scheduledAt ? new Date(scheduledAt).toISOString() : null,
      status: !publishImmediately && isScheduled ? 'scheduled' : 'draft',
      created_by: staff?.id,
    }).select('id').single()
    if (error || !createdPost) {
      showToast('Failed to create post', 'error')
      return null
    } else {
      showToast(publishImmediately ? 'Post created; sending to the platform…' : isScheduled ? 'Post scheduled!' : 'Draft saved!', 'success')
      setContent('')
      setImageUrl(null)
      setScheduledAt('')
      setIsScheduled(false)
      load()
      return createdPost.id
    }
  }

  const uploadSocialMedia = async (file?: File) => {
    if (!file) return
    if (!staff?.business_id) {
      showToast('Select a business before uploading media.', 'error')
      return
    }
    if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) {
      showToast('Use a JPG, PNG, or WebP image.', 'error')
      return
    }
    if (file.size > 8 * 1024 * 1024) {
      showToast('Social images must be 8 MB or smaller.', 'error')
      return
    }

    setUploadingMedia(true)
    const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, '_')
    const path = `${staff.business_id}/social/${crypto.randomUUID()}-${safeName}`
    const { error: uploadError } = await supabase.storage.from('brand-assets').upload(path, file, {
      contentType: file.type,
      cacheControl: '3600',
      upsert: false,
    })
    if (uploadError) {
      showToast('Image upload failed. Try again.', 'error')
      setUploadingMedia(false)
      return
    }
    const { data: publicUrl } = supabase.storage.from('brand-assets').getPublicUrl(path)
    setImageUrl(publicUrl.publicUrl)
    setUploadingMedia(false)
    showToast('Image ready for your social post.', 'success')
  }

  const connectMeta = async () => {
    const { data, error } = await supabase.functions.invoke('social-oauth-start', { body: {} })
    if (error || !data?.authorizationUrl) {
      showToast(data?.error || 'Meta connection is not configured yet.', 'error')
      return
    }
    window.location.assign(data.authorizationUrl)
  }

  const publishPost = async (id: string) => {
    const { data, error } = await supabase.functions.invoke('social-publish', { body: { postId: id } })
    if (error) {
      showToast('Publishing failed. Check the connection and try again.', 'error')
      return
    }
    if (data?.status !== 'published') {
      showToast(data?.error || 'The platform did not confirm publication.', 'error')
      load()
      return
    }
    showToast('Post published successfully', 'success')
    load()
  }

  const deletePost = async (id: string) => {
    const { error } = await supabase.from('social_posts').delete().eq('id', id)
    if (error) { showToast('Could not delete the post. Please try again.', 'error'); return }
    showToast('Post deleted', 'info')
    load()
  }

  const saveBranding = async () => {
    const { error } = await supabase
      .from('businesses')
      .update({
        brand_name: brandName,
        brand_tagline: brandTagline,
        brand_colors: JSON.stringify([primaryColor, secondaryColor]),
      })
      .eq('id', staff?.business_id)
    if (error) {
      showToast('Failed to save branding', 'error')
    } else {
      showToast('Branding saved!', 'success')
    }
  }

  const addBrandAsset = async (type: BrandAsset['asset_type']) => {
    const name = prompt(`Enter ${type} name:`)
    if (!name) return
    const url = prompt(`Enter file URL (or leave empty):`)
    const { error } = await supabase.from('brand_assets').insert({
      business_id: staff?.business_id,
      name,
      asset_type: type,
      file_url: url || null,
    })
    if (error) {
      showToast('Failed to add asset', 'error')
    } else {
      showToast('Asset added!', 'success')
      load()
    }
  }

  const PlatformIcon = ({ platform }: { platform: string }) => {
    const p = PLATFORMS.find((x) => x.id === platform)
    if (!p) return null
    return <p.icon className="w-4 h-4" />
  }

  const tabs = [
    { id: 'posts', label: 'Posts', icon: Send },
    { id: 'metrics', label: 'Metrics', icon: BarChart3 },
    { id: 'branding', label: 'Branding', icon: Palette },
  ]

  return (
    <EntitlementGate feature="social_media" modal={true}>
    <div>
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-medium text-black">Social Media</h1>
          <p className="text-sm text-black mt-0.5">Manage posts, track metrics, and build your brand</p>
        </div>
        <button onClick={connectMeta} className="inline-flex items-center gap-2 rounded-lg avenize-gradient text-white px-4 py-2 text-sm font-medium hover:opacity-90 transition">
          <Globe size={14} /> Connect Meta
        </button>
      </div>
      {connections.some((connection) => connection.connected) && (
        <div className="mb-5 flex flex-wrap items-center gap-2 text-xs text-black">
          <span className="font-medium">Connected:</span>
          {connections.filter((connection) => connection.connected).map((connection) => (
            <span key={connection.id} className="rounded-full border border-black/10 px-3 py-1">
              {connection.platform} · {connection.account_username || connection.account_name || 'Account'}
            </span>
          ))}
        </div>
      )

      {/* Tabs */}
      <div className="flex gap-1 bg-white rounded-xl p-1 border border-black/[0.06] mb-6 w-fit">
        {tabs.map((tab) => {
          const Icon = tab.icon
          return (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id as typeof activeTab)}
              className={`flex items-center gap-1.5 px-4 py-2 rounded-lg text-sm font-medium transition ${
                activeTab === tab.id
                  ? 'avenize-gradient text-white'
                  : 'text-black hover:text-black'
              }`}
            >
              <Icon size={14} />
              {tab.label}
            </button>
          )
        })}
      </div>

      {/* POSTS TAB */}
      {activeTab === 'posts' && (
        <div className="space-y-6">
          {/* Compose */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-4">
            <div className="flex flex-wrap gap-2 mb-3">
              {PLATFORMS.map((p) => (
                <button
                  key={p.id}
                  onClick={() => setPlatform(p.id as SocialPost['platform'])}
                  className={`flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-medium transition ${
                    platform === p.id
                      ? `${p.color} text-white`
                      : 'bg-black/[0.04] text-black/60 hover:bg-black/[0.08]'
                  }`}
                >
                  <p.icon size={12} />
                  {p.name}
                </button>
              ))}
            </div>
            <textarea
              value={content}
              onChange={(e) => setContent(e.target.value)}
              placeholder="What's on your mind? Write your post here..."
              className="w-full h-28 resize-none rounded-lg border border-black/10 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-[#111111]/30"
            />
            <div className="mt-3 flex flex-wrap items-center gap-3">
              <label className="inline-flex cursor-pointer items-center gap-2 rounded-lg border border-black/10 px-3 py-2 text-xs font-medium text-black hover:bg-black/[0.03]">
                <Image size={14} />
                {uploadingMedia ? 'Uploading image…' : 'Add image'}
                <input
                  type="file"
                  accept="image/jpeg,image/png,image/webp"
                  disabled={uploadingMedia}
                  onChange={(event) => {
                    const file = event.target.files?.[0]
                    void uploadSocialMedia(file)
                    event.target.value = ''
                  }}
                  className="sr-only"
                />
              </label>
              {imageUrl && (
                <div className="flex items-center gap-2">
                  <img src={imageUrl} alt="Social post preview" className="h-12 w-12 rounded-lg object-cover" />
                  <button type="button" onClick={() => setImageUrl(null)} className="text-xs text-[var(--av-danger)] hover:underline">Remove image</button>
                </div>
              )}
              {platform === 'instagram' && <span className="text-xs text-black/60">Instagram feed posts require an image.</span>}
            </div>
            <div className="flex items-center justify-between mt-3">
              <label className="flex items-center gap-2 text-xs text-black cursor-pointer">
                <Calendar size={14} />
                <input
                  type="datetime-local"
                  value={scheduledAt}
                  onChange={(e) => {
                    setScheduledAt(e.target.value)
                    setIsScheduled(Boolean(e.target.value))
                  }}
                  className="border border-black/10 rounded px-2 py-1"
                />
              </label>
              <div className="flex gap-2">
                <button
                  onClick={createPost}
                  className="rounded-lg bg-[var(--av-text)] text-white px-4 py-2 text-sm font-medium hover:opacity-90 transition"
                >
                  {isScheduled ? 'Schedule' : 'Save Draft'}
                </button>
                {content.trim() && (
                  <button
                    onClick={async () => {
                      const postId = await createPost(true)
                      if (postId) await publishPost(postId)
                    }}
                    className="rounded-lg avenize-gradient text-white px-4 py-2 text-sm font-medium hover:opacity-90 transition"
                  >
                    Post Now
                  </button>
                )}
              </div>
            </div>
          </div>

          {/* Posts Feed */}
          {loading ? (
            <ListSkeleton items={4} />
          ) : (
            <div className="space-y-3">
              {posts.map((post) => (
                <div key={post.id} className="bg-white rounded-2xl border border-black/[0.06] p-4">
                  <div className="flex items-center justify-between mb-2">
                    <div className="flex items-center gap-2">
                      <span className={`w-8 h-8 rounded-full ${PLATFORMS.find(p => p.id === post.platform)?.color} flex items-center justify-center text-white`}>
                        <PlatformIcon platform={post.platform} />
                      </span>
                      <span className="text-sm font-medium text-black capitalize">{post.platform}</span>
                      <span className={`text-xs px-2 py-0.5 rounded-full ${
                        post.status === 'published' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' :
                        post.status === 'scheduled' ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' :
                        post.status === 'failed' ? 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' :
                        post.status === 'review_required' ? 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' :
                        'bg-white text-black'
                      }`}>
                        {post.status}
                      </span>
                    </div>
                    <div className="flex gap-2">
                      {(post.status === 'draft' || post.status === 'failed') && (
                        <button
                          onClick={() => publishPost(post.id)}
                          className="text-xs text-[#111111] hover:underline"
                        >
                          Publish
                        </button>
                      )}
                      <button
                        onClick={() => deletePost(post.id)}
                        className="text-xs text-[var(--av-danger)] hover:underline"
                      >
                        Delete
                      </button>
                    </div>
                  </div>
                  <p className="text-sm text-black mb-3">{post.content}</p>
                  {post.status === 'published' && (
                    <div className="flex items-center gap-4 text-xs text-black">
                      <span className="flex items-center gap-1"><Heart size={12} /> {post.likes_count}</span>
                      <span className="flex items-center gap-1"><MessageCircle size={12} /> {post.comments_count}</span>
                      <span className="flex items-center gap-1"><Share2 size={12} /> {post.shares_count}</span>
                      <span className="flex items-center gap-1"><Eye size={12} /> {post.impressions_count} views</span>
                    </div>
                  )}
                  {post.status === 'review_required' && (
                    <p className="text-xs text-[var(--av-warning)] mb-2">Provider result needs reconciliation. Do not retry until the account is checked.</p>
                  )}
                  {post.status === 'failed' && post.publish_error && (
                    <p className="text-xs text-[var(--av-danger)] mb-2">{post.publish_error}</p>
                  )}
                  {post.status === 'publishing' && (
                    <p className="text-xs text-black mb-2">Publishing to {post.platform}…</p>
                  )}
                  {post.status === 'scheduled' && post.scheduled_at && (
                    <p className="text-xs text-black">
                      Scheduled for {formatDateTime(post.scheduled_at)}
                    </p>
                  )}
                </div>
              ))}
              {posts.length === 0 && (
                <div className="text-center py-12 text-black">
                  <Send size={32} className="mx-auto mb-2 opacity-30" />
                  <p className="text-sm">No posts yet. Create your first post above!</p>
                </div>
              )}
            </div>
          )}
        </div>
      )}

      {/* METRICS TAB */}
      {activeTab === 'metrics' && (
        <div className="space-y-6">
          {loading ? (
            <ListSkeleton items={5} />
          ) : (
            <>
              {/* Platform Cards */}
              <div className="grid grid-cols-2 md:grid-cols-5 gap-3">
                {PLATFORMS.map((p) => {
                  const platformMetrics = metrics.filter(m => m.platform === p.id)
                  const totalFollowers = platformMetrics.reduce((sum, m) => sum + m.followers_count, 0)
                  const totalEngagement = platformMetrics.reduce((sum, m) => sum + m.engagement_count, 0)
                  return (
                    <div key={p.id} className="bg-white rounded-2xl border border-black/[0.06] p-4">
                      <div className="flex items-center gap-2 mb-3">
                        <span className={`w-8 h-8 rounded-full ${p.color} flex items-center justify-center text-white`}>
                          <p.icon size={14} />
                        </span>
                        <span className="text-sm font-medium">{p.name}</span>
                      </div>
                      <div className="space-y-1">
                        <div className="flex justify-between text-xs">
                          <span className="text-black">Followers</span>
                          <span className="font-medium">{formatNumber(totalFollowers)}</span>
                        </div>
                        <div className="flex justify-between text-xs">
                          <span className="text-black">Engagement</span>
                          <span className="font-medium">{formatNumber(totalEngagement)}</span>
                        </div>
                      </div>
                    </div>
                  )
                })}
              </div>

              {/* Quick Stats */}
              <div className="bg-white rounded-2xl border border-black/[0.06] p-4">
                <p className="text-sm font-medium text-black mb-3">Total Performance</p>
                <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                  <div className="text-center p-3 bg-black/[0.02] rounded-xl">
                    <p className="text-2xl font-semibold text-black">
                      {formatNumber(metrics.reduce((sum, m) => sum + m.followers_count, 0))}
                    </p>
                    <p className="text-xs text-black mt-1">Total Followers</p>
                  </div>
                  <div className="text-center p-3 bg-black/[0.02] rounded-xl">
                    <p className="text-2xl font-semibold text-black">
                      {formatNumber(metrics.reduce((sum, m) => sum + m.engagement_count, 0))}
                    </p>
                    <p className="text-xs text-black mt-1">Engagements</p>
                  </div>
                  <div className="text-center p-3 bg-black/[0.02] rounded-xl">
                    <p className="text-2xl font-semibold text-black">
                      {formatNumber(metrics.reduce((sum, m) => sum + m.impressions_count, 0))}
                    </p>
                    <p className="text-xs text-black mt-1">Impressions</p>
                  </div>
                  <div className="text-center p-3 bg-black/[0.02] rounded-xl">
                    <p className="text-2xl font-semibold text-black">
                      {formatNumber(metrics.reduce((sum, m) => sum + m.reach_count, 0))}
                    </p>
                    <p className="text-xs text-black mt-1">Reach</p>
                  </div>
                </div>
              </div>

              {/* Note about manual metrics entry */}
              <p className="text-xs text-black text-center">
                Metrics are synced manually or via integrations. Full analytics connections come in a later phase.
              </p>
            </>
          )}
        </div>
      )}

      {/* BRANDING TAB */}
      {activeTab === 'branding' && (
        <div className="space-y-6">
          {/* Brand Identity */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-4">
            <p className="text-sm font-medium text-black mb-4">Brand Identity</p>
            <div className="space-y-4">
              <div>
                <label className="text-xs text-black block mb-1">Brand Name</label>
                <input
                  value={brandName}
                  onChange={(e) => setBrandName(e.target.value)}
                  placeholder="Your brand name"
                  className="w-full max-w-sm rounded-lg border border-black/10 px-3 py-2 text-sm"
                />
              </div>
              <div>
                <label className="text-xs text-black block mb-1">Tagline</label>
                <input
                  value={brandTagline}
                  onChange={(e) => setBrandTagline(e.target.value)}
                  placeholder="Your brand tagline"
                  className="w-full max-w-sm rounded-lg border border-black/10 px-3 py-2 text-sm"
                />
              </div>
              <button
                onClick={saveBranding}
                className="rounded-lg avenize-gradient text-white px-4 py-2 text-sm font-medium hover:opacity-90 transition"
              >
                Save Branding
              </button>
            </div>
          </div>

          {/* Brand Colors */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-4">
            <p className="text-sm font-medium text-black mb-4">Brand Colors</p>
            <div className="flex items-center gap-4">
              <div>
                <label className="text-xs text-black block mb-1">Primary</label>
                <div className="flex items-center gap-2">
                  <input
                    type="color"
                    value={primaryColor}
                    onChange={(e) => setPrimaryColor(e.target.value)}
                    className="w-10 h-10 rounded-lg border border-black/10 cursor-pointer"
                  />
                  <input
                    value={primaryColor}
                    onChange={(e) => setPrimaryColor(e.target.value)}
                    className="rounded-lg border border-black/10 px-2 py-1 text-xs w-20"
                  />
                </div>
              </div>
              <div>
                <label className="text-xs text-black block mb-1">Secondary</label>
                <div className="flex items-center gap-2">
                  <input
                    type="color"
                    value={secondaryColor}
                    onChange={(e) => setSecondaryColor(e.target.value)}
                    className="w-10 h-10 rounded-lg border border-black/10 cursor-pointer"
                  />
                  <input
                    value={secondaryColor}
                    onChange={(e) => setSecondaryColor(e.target.value)}
                    className="rounded-lg border border-black/10 px-2 py-1 text-xs w-20"
                  />
                </div>
              </div>
            </div>
            <div className="mt-4 flex gap-2">
              <div
                className="w-20 h-20 rounded-xl"
                style={{ backgroundColor: primaryColor }}
              />
              <div
                className="w-20 h-20 rounded-xl"
                style={{ backgroundColor: secondaryColor }}
              />
              <div
                className="w-20 h-20 rounded-xl avenize-gradient"
              />
            </div>
          </div>

          {/* Brand Assets */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-4">
            <p className="text-sm font-medium text-black mb-4">Brand Assets</p>
            <div className="grid grid-cols-2 md:grid-cols-5 gap-3">
              {['logo', 'banner', 'avatar', 'template'].map((type) => (
                <button
                  key={type}
                  onClick={() => addBrandAsset(type as BrandAsset['asset_type'])}
                  className="aspect-square rounded-xl border-2 border-dashed border-black/10 flex flex-col items-center justify-center gap-2 text-black hover:border-[#111111] hover:text-[#111111] transition"
                >
                  <Image size={20} />
                  <span className="text-xs capitalize">{type}</span>
                </button>
              ))}
            </div>
            {brandAssets.length > 0 && (
              <div className="mt-4 space-y-2">
                {brandAssets.map((asset) => (
                  <div key={asset.id} className="flex items-center justify-between py-2 border-b border-black/5">
                    <div className="flex items-center gap-2">
                      {asset.color_hex && (
                        <div
                          className="w-6 h-6 rounded"
                          style={{ backgroundColor: asset.color_hex }}
                        />
                      )}
                      <span className="text-sm">{asset.name}</span>
                      <span className="text-xs text-black capitalize">({asset.asset_type})</span>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
    </EntitlementGate>
  )
}
