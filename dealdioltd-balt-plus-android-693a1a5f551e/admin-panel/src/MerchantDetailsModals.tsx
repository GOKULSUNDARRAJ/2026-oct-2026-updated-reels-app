import {
  Store, Users, Video, Image as ImageIcon, Heart, MessageSquare,
  Trash2, Eye, EyeOff, Upload, AlertTriangle, RefreshCw, X
} from 'lucide-react';
import { WeeklyHoursEditor } from './WeeklyHoursEditor';

export function MerchantDetailsModals(props: any) {
  const {
    merchantId, merchant, reels, posts, DEFAULT_PLACEHOLDER,
    showAddContentModal, setShowAddContentModal, handleCreateContent,
    contentType, setContentType, contentVideoUrl, setContentVideoUrl,
    contentImageUrl, setContentImageUrl, contentCaption, setContentCaption,
    contentMusicName, setContentMusicName, contentIsPublished, setContentIsPublished,
    isUploadingMedia, handleFileUpload,
    showEditContentModal, setShowEditContentModal, editingContent, setEditingContent, handleSaveEditContent,
    showEditProfileModal, setShowEditProfileModal, handleSaveProfile,
    editIsRewardEnabled, setEditIsRewardEnabled, editShopId, setEditShopId,
    editUsername, setEditUsername, editCategory, setEditCategory,
    editEmail, setEditEmail, editPhone, setEditPhone,
    editPassword, setEditPassword, editWebsite, setEditWebsite,
    editBio, setEditBio, editLocation, setEditLocation,
    editAddress, setEditAddress, editStatus, setEditStatus,
    editStatusReason, setEditStatusReason, editOpeningHours, setEditOpeningHours,
    isUploadingCover, editCoverImage, setEditCoverImage, modalCoverFileRef,
    isUploadingAvatar, editUserPhoto, setEditUserPhoto, modalAvatarFileRef,
    setShowMapModal, editLatitude, setEditLatitude, editLongitude, setEditLongitude,
    savingProfile, showMapModal, handleMapSearch, mapSearchQuery, setMapSearchQuery,
    handleSearchInputChange, suggestions, showSuggestions, setShowSuggestions,
    isGeocoding, searchResults, presetLocations,
    showContentDetailsModal, setShowContentDetailsModal, selectedContent, setSelectedContent,
    contentSwipesTotal, contentSwipes, handleTogglePublish, handleDeleteContent,
    contentDetailsTab, setContentDetailsTab, contentLikesTotal, contentCommentsTotal,
    contentDealSwipesTotal, contentSwipesLoading,
    contentLikesLoading, contentLikes, contentLikesTotalPages, contentLikesPage, fetchContentLikes,
    contentCommentsLoading, contentComments, handleDeleteComment, contentCommentsTotalPages, contentCommentsPage, fetchContentComments,
    showDeleteShopModal, setShowDeleteShopModal, isDeletingShop, handleDeleteShop,
    showStatusModal, setShowStatusModal, isUpdatingStatus, targetStatus,
    statusReasonInput, setStatusReasonInput, handleConfirmStatusChange
  } = props;

  return (
    <>
      {/* --- MODAL 1: ADD CONTENT (REEL / POST) --- */}
      {showAddContentModal && (
        <div style={{ position: 'fixed', top: 0, left: 0, right: 0, bottom: 0, backgroundColor: 'rgba(15, 23, 42, 0.65)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1000, padding: '20px' }}>
          <div style={{ backgroundColor: 'white', borderRadius: '18px', width: '100%', maxWidth: '520px', padding: '28px', maxHeight: '90vh', overflowY: 'auto', boxShadow: '0 25px 50px -12px rgba(15, 23, 42, 0.25)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
              <h2 style={{ fontSize: '20px', fontWeight: 800, color: '#0F172A', margin: 0 }}>
                Publish New {contentType === 'REEL' ? 'Reel' : 'Post'}
              </h2>
              <button onClick={() => setShowAddContentModal(false)} style={{ background: 'none', border: 'none', color: '#64748B' }}>
                <X size={20} />
              </button>
            </div>

            <form onSubmit={handleCreateContent}>
              <div style={{ display: 'flex', gap: '8px', marginBottom: '18px' }}>
                <button
                  type="button"
                  onClick={() => setContentType('REEL')}
                  style={{
                    flex: 1,
                    padding: '10px',
                    borderRadius: '10px',
                    border: '1px solid #CBD5E1',
                    backgroundColor: contentType === 'REEL' ? '#0F172A' : 'white',
                    color: contentType === 'REEL' ? 'white' : '#64748B',
                    fontWeight: 700,
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    gap: '6px'
                  }}
                >
                  <Video size={16} /> Short Reel (Video)
                </button>
                <button
                  type="button"
                  onClick={() => setContentType('POST')}
                  style={{
                    flex: 1,
                    padding: '10px',
                    borderRadius: '10px',
                    border: '1px solid #CBD5E1',
                    backgroundColor: contentType === 'POST' ? '#0F172A' : 'white',
                    color: contentType === 'POST' ? 'white' : '#64748B',
                    fontWeight: 700,
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    gap: '6px'
                  }}
                >
                  <ImageIcon size={16} /> Image Post
                </button>
              </div>

              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>
                  {contentType === 'REEL' ? 'Video File / URL' : 'Image File / URL'}
                </label>
                <div style={{ display: 'flex', gap: '8px' }}>
                  <input
                    type="text"
                    value={contentType === 'REEL' ? contentVideoUrl : contentImageUrl}
                    onChange={(e) => contentType === 'REEL' ? setContentVideoUrl(e.target.value) : setContentImageUrl(e.target.value)}
                    placeholder={contentType === 'REEL' ? 'https://... or upload video' : 'https://... or upload image'}
                    style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
                  />
                  <label style={{
                    padding: '10px 14px',
                    backgroundColor: '#F1F5F9',
                    color: '#334155',
                    borderRadius: '8px',
                    border: '1px solid #CBD5E1',
                    fontWeight: 600,
                    fontSize: '12px',
                    cursor: 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    gap: '4px'
                  }}>
                    <Upload size={14} /> Upload
                    <input
                      type="file"
                      accept={contentType === 'REEL' ? 'video/*' : 'image/*'}
                      style={{ display: 'none' }}
                      onChange={(e) => {
                        if (e.target.files && e.target.files[0]) {
                          handleFileUpload(e.target.files[0], contentType === 'REEL' ? 'content-video' : 'content-img');
                        }
                      }}
                    />
                  </label>
                </div>
              </div>

              {contentType === 'REEL' && (
                <div style={{ marginBottom: '14px' }}>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Thumbnail Image (Optional)</label>
                  <div style={{ display: 'flex', gap: '8px' }}>
                    <input
                      type="text"
                      value={contentImageUrl}
                      onChange={(e) => setContentImageUrl(e.target.value)}
                      placeholder="https://... cover thumbnail image"
                      style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
                    />
                    <label style={{ padding: '10px 14px', backgroundColor: '#F1F5F9', color: '#334155', borderRadius: '8px', border: '1px solid #CBD5E1', fontWeight: 600, fontSize: '12px', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '4px' }}>
                      <Upload size={14} /> Upload
                      <input type="file" accept="image/*" style={{ display: 'none' }} onChange={(e) => {
                        if (e.target.files && e.target.files[0]) handleFileUpload(e.target.files[0], 'content-img');
                      }} />
                    </label>
                  </div>
                </div>
              )}

              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Caption &amp; Hashtags</label>
                <textarea
                  value={contentCaption}
                  onChange={(e) => setContentCaption(e.target.value)}
                  placeholder="Tell your customers about this dish, deal, or reel..."
                  rows={3}
                  required
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
                />
              </div>

              {contentType === 'REEL' && (
                <div style={{ marginBottom: '14px' }}>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Audio Track Name</label>
                  <input
                    type="text"
                    value={contentMusicName}
                    onChange={(e) => setContentMusicName(e.target.value)}
                    placeholder="e.g. Original Audio - Shop Beat"
                    style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
                  />
                </div>
              )}

              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '20px' }}>
                <input
                  type="checkbox"
                  id="pubNow"
                  checked={contentIsPublished}
                  onChange={(e) => setContentIsPublished(e.target.checked)}
                />
                <label htmlFor="pubNow" style={{ fontSize: '13px', color: '#334155', fontWeight: 500, cursor: 'pointer' }}>
                  Publish immediately (visible to all mobile users)
                </label>
              </div>

              <div style={{ display: 'flex', gap: '10px' }}>
                <button
                  type="button"
                  onClick={() => setShowAddContentModal(false)}
                  style={{ flex: 1, padding: '11px', backgroundColor: '#F1F5F9', color: '#475569', border: 'none', borderRadius: '10px', fontWeight: 700 }}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={isUploadingMedia}
                  className="btn-saas btn-saas-primary btn-saas-rect"
                  style={{ flex: 2, padding: '11px' }}
                >
                  {isUploadingMedia ? 'Uploading media...' : 'Publish Content'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* --- MODAL 2: EDIT CONTENT --- */}
      {showEditContentModal && editingContent && (
        <div style={{ position: 'fixed', top: 0, left: 0, right: 0, bottom: 0, backgroundColor: 'rgba(15, 23, 42, 0.65)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1000, padding: '20px' }}>
          <div style={{ backgroundColor: 'white', borderRadius: '18px', width: '100%', maxWidth: '480px', padding: '28px', boxShadow: '0 25px 50px -12px rgba(15, 23, 42, 0.25)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
              <h2 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: 0 }}>
                Edit {editingContent.type || 'Content'}
              </h2>
              <button onClick={() => setShowEditContentModal(false)} style={{ background: 'none', border: 'none', color: '#64748B' }}>
                <X size={20} />
              </button>
            </div>

            <form onSubmit={handleSaveEditContent}>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Caption</label>
                <textarea
                  value={editingContent.caption || ''}
                  onChange={(e) => setEditingContent({ ...editingContent, caption: e.target.value })}
                  rows={3}
                  required
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
                />
              </div>

              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Thumbnail / Image URL</label>
                <input
                  type="text"
                  value={editingContent.imageUrl || ''}
                  onChange={(e) => setEditingContent({ ...editingContent, imageUrl: e.target.value })}
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
                />
              </div>

              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '20px' }}>
                <input
                  type="checkbox"
                  id="editPub"
                  checked={editingContent.isPublished !== false && editingContent.status !== 'unpublished'}
                  onChange={(e) => setEditingContent({ ...editingContent, isPublished: e.target.checked })}
                />
                <label htmlFor="editPub" style={{ fontSize: '13px', color: '#334155', fontWeight: 500, cursor: 'pointer' }}>
                  Published (visible in mobile app)
                </label>
              </div>

              <div style={{ display: 'flex', gap: '10px' }}>
                <button
                  type="button"
                  onClick={() => setShowEditContentModal(false)}
                  style={{ flex: 1, padding: '10px', backgroundColor: '#F1F5F9', color: '#475569', border: 'none', borderRadius: '10px', fontWeight: 700 }}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="btn-saas btn-saas-dark btn-saas-rect"
                  style={{ flex: 1, padding: '10px' }}
                >
                  Save Changes
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* --- MODAL 3: EDIT SHOP PROFILE --- */}
      {showEditProfileModal && (
        <div style={{ position: 'fixed', top: 0, left: 0, right: 0, bottom: 0, backgroundColor: 'rgba(15, 23, 42, 0.65)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1000, padding: '20px' }}>
          <div style={{ backgroundColor: 'white', borderRadius: '18px', width: '100%', maxWidth: '860px', padding: '32px', maxHeight: '90vh', overflowY: 'auto', overflowX: 'hidden', boxShadow: '0 25px 50px -12px rgba(15, 23, 42, 0.25)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
              <h2 style={{ fontSize: '20px', fontWeight: 800, color: '#0F172A', margin: 0 }}>
                Edit Shop Profile &amp; Details
              </h2>
              <button onClick={() => setShowEditProfileModal(false)} style={{ background: 'none', border: 'none', color: '#64748B' }}>
                <X size={20} />
              </button>
            </div>

            <form onSubmit={handleSaveProfile}>
              {/* MyDD Point Shop ID */}
              <div style={{
                backgroundColor: '#F0FDFA',
                border: '1.5px solid #99F6E4',
                borderRadius: '10px',
                padding: '12px 16px',
                marginBottom: '16px',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: '12px'
              }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                  <Store size={18} color="#0D9488" />
                  <div>
                    <strong style={{ fontSize: '13px', color: '#0F766E' }}>MyDD Point Shop ID (Branch ID)</strong>
                    <p style={{ margin: 0, fontSize: '11.5px', color: '#64748B' }}>Linked MyDD merchant branch/agent ID for wallet &amp; loyalty</p>
                  </div>
                </div>
                <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                  <button
                    type="button"
                    onClick={() => setEditIsRewardEnabled(!editIsRewardEnabled)}
                    style={{
                      padding: '8px 12px',
                      borderRadius: '8px',
                      border: `1.5px solid ${editIsRewardEnabled ? '#86EFAC' : '#FCA5A5'}`,
                      backgroundColor: editIsRewardEnabled ? '#F0FDF4' : '#FEF2F2',
                      color: editIsRewardEnabled ? '#15803D' : '#B91C1C',
                      fontSize: '12px',
                      fontWeight: 700,
                      cursor: 'pointer',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '6px',
                      whiteSpace: 'nowrap'
                    }}
                  >
                    <span style={{ width: '7px', height: '7px', borderRadius: '50%', backgroundColor: editIsRewardEnabled ? '#22C55E' : '#EF4444' }} />
                    {editIsRewardEnabled ? 'Rewards: Enabled' : 'Rewards: Disabled'}
                  </button>
                  <div style={{ width: '150px' }}>
                    <input
                      type="text"
                      value={editShopId}
                      onChange={(e) => setEditShopId(e.target.value)}
                      placeholder="e.g. 12983"
                      style={{
                        width: '100%',
                        padding: '8px 12px',
                        borderRadius: '8px',
                        border: '1.5px solid #5EEAD4',
                        fontSize: '13px',
                        fontWeight: 700,
                        color: '#0F172A',
                        backgroundColor: '#FFFFFF'
                      }}
                    />
                  </div>
                </div>
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Shop Name *</label>
                  <input type="text" value={editUsername} onChange={(e) => setEditUsername(e.target.value)} required placeholder="e.g. Morley's Chicken" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Business Category</label>
                  <input type="text" value={editCategory} onChange={(e) => setEditCategory(e.target.value)} placeholder="e.g. Restaurant & Food" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Email</label>
                  <input type="email" value={editEmail} onChange={(e) => setEditEmail(e.target.value)} placeholder="shop@example.com" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Phone Number</label>
                  <input type="text" value={editPhone} onChange={(e) => setEditPhone(e.target.value)} placeholder="+44 20 7946 0921" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Password (leave blank to keep current)</label>
                  <input 
                    type="password" 
                    value={editPassword} 
                    onChange={(e) => setEditPassword(e.target.value)} 
                    placeholder="••••••••" 
                    autoComplete="new-password"
                    style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} 
                  />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Website URL</label>
                  <input type="text" value={editWebsite} onChange={(e) => setEditWebsite(e.target.value)} placeholder="e.g. https://myshop.com" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
              </div>

              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Bio / Description</label>
                <textarea value={editBio} onChange={(e) => setEditBio(e.target.value)} rows={2} placeholder="Fast Food • Fresh Burgers & Deals" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px', resize: 'vertical' }} />
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>City / Location Name</label>
                  <input type="text" value={editLocation} onChange={(e) => setEditLocation(e.target.value)} placeholder="e.g. London / Chennai" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Full Street Address</label>
                  <input type="text" value={editAddress} onChange={(e) => setEditAddress(e.target.value)} placeholder="e.g. Johanna St Lower Marsh, London SE1 7RH, UK" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
              </div>

              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Account Status</label>
                <select value={editStatus} onChange={(e) => setEditStatus(e.target.value)} style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px', backgroundColor: 'white' }}>
                  <option value="active">Active (Visible)</option>
                  <option value="suspended">Suspended</option>
                  <option value="deactivated">Deactivated</option>
                </select>
                {editStatus !== 'active' && (
                  <div style={{ marginTop: '10px' }}>
                    <label style={{ display: 'block', fontSize: '12px', fontWeight: 600, color: '#991B1B', marginBottom: '6px' }}>
                      Reason for {editStatus === 'suspended' ? 'Suspension' : 'Deactivation'} (optional)
                    </label>
                    <input
                      type="text"
                      value={editStatusReason}
                      onChange={(e) => setEditStatusReason(e.target.value)}
                      placeholder="e.g., Policy violation, pending verification..."
                      style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #FCA5A5', fontSize: '14px', backgroundColor: '#FEF2F2' }}
                    />
                  </div>
                )}
              </div>

              <div style={{ marginBottom: '16px' }}>
                <WeeklyHoursEditor
                  value={editOpeningHours}
                  onChange={setEditOpeningHours}
                />
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '6px' }}>
                    <label style={{ fontSize: '13px', fontWeight: 600, color: '#334155' }}>Cover Image URL</label>
                    {isUploadingCover && <span style={{ fontSize: '11px', color: '#F05123', fontWeight: 700 }}>Uploading...</span>}
                  </div>
                  <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
                    <img 
                      src={editCoverImage || DEFAULT_PLACEHOLDER} 
                      alt="Cover preview" 
                      onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                      style={{ width: '38px', height: '38px', borderRadius: '6px', objectFit: 'cover', border: '1px solid #CBD5E1', flexShrink: 0 }} 
                    />
                    <input 
                      type="text" 
                      value={editCoverImage} 
                      onChange={(e) => setEditCoverImage(e.target.value)} 
                      placeholder="https://..." 
                      style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px', minWidth: 0 }} 
                    />
                    <button 
                      type="button" 
                      disabled={isUploadingCover}
                      onClick={() => modalCoverFileRef.current?.click()}
                      style={{ padding: '10px 12px', backgroundColor: '#F1F5F9', border: '1px solid #CBD5E1', borderRadius: '8px', fontSize: '12px', fontWeight: 600, color: '#334155', display: 'flex', alignItems: 'center', gap: '4px' }}
                    >
                      <Upload size={14} /> Upload
                    </button>
                    <input 
                      ref={modalCoverFileRef}
                      type="file" 
                      accept="image/*" 
                      style={{ display: 'none' }} 
                      onChange={(e) => {
                        const file = e.target.files?.[0];
                        if (file) handleFileUpload(file, 'cover');
                        e.target.value = '';
                      }} 
                    />
                  </div>
                </div>
                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '6px' }}>
                    <label style={{ fontSize: '13px', fontWeight: 600, color: '#334155' }}>Profile Photo / Logo URL</label>
                    {isUploadingAvatar && <span style={{ fontSize: '11px', color: '#F05123', fontWeight: 700 }}>Uploading...</span>}
                  </div>
                  <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
                    <img 
                      src={editUserPhoto || DEFAULT_PLACEHOLDER} 
                      alt="Logo preview" 
                      onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                      style={{ width: '38px', height: '38px', borderRadius: '50%', objectFit: 'cover', border: '1px solid #CBD5E1', flexShrink: 0 }} 
                    />
                    <input 
                      type="text" 
                      value={editUserPhoto} 
                      onChange={(e) => setEditUserPhoto(e.target.value)} 
                      placeholder="https://..." 
                      style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px', minWidth: 0 }} 
                    />
                    <button 
                      type="button" 
                      disabled={isUploadingAvatar}
                      onClick={() => modalAvatarFileRef.current?.click()}
                      style={{ padding: '10px 12px', backgroundColor: '#F1F5F9', border: '1px solid #CBD5E1', borderRadius: '8px', fontSize: '12px', fontWeight: 600, color: '#334155', display: 'flex', alignItems: 'center', gap: '4px' }}
                    >
                      <Upload size={14} /> Upload
                    </button>
                    <input 
                      ref={modalAvatarFileRef}
                      type="file" 
                      accept="image/*" 
                      style={{ display: 'none' }} 
                      onChange={(e) => {
                        const file = e.target.files?.[0];
                        if (file) handleFileUpload(file, 'photo');
                        e.target.value = '';
                      }} 
                    />
                  </div>
                </div>
              </div>

              {/* Pin on Map Selector */}
              <div style={{ marginBottom: '18px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Store Map Coordinates &amp; Pin</label>
                <div 
                  onClick={() => setShowMapModal(true)}
                  style={{ 
                    padding: '12px 16px', 
                    borderRadius: '10px', 
                    border: '1.5px dashed #CBD5E1', 
                    backgroundColor: '#F8FAFC', 
                    cursor: 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between'
                  }}
                >
                  <div>
                    <div style={{ fontWeight: 700, fontSize: '14px', color: editLocation ? '#0F172A' : '#64748B' }}>
                      📍 {editLocation || 'Click to pick shop location on interactive map'}
                    </div>
                    {editAddress && (
                      <div style={{ fontSize: '12px', color: '#64748B', marginTop: '2px' }}>
                        {editAddress} ({editLatitude.toFixed(4)}, {editLongitude.toFixed(4)})
                      </div>
                    )}
                  </div>
                  <span style={{ color: '#F05123', fontWeight: 700, fontSize: '12px', whiteSpace: 'nowrap' }}>
                    {editLocation ? 'Edit Pin Map 📍' : 'Set Pin Map 📍'}
                  </span>
                </div>
              </div>

              <div style={{ display: 'flex', gap: '12px' }}>
                <button type="button" onClick={() => setShowEditProfileModal(false)} style={{ flex: 1, padding: '12px', backgroundColor: '#F1F5F9', color: '#334155', border: 'none', borderRadius: '10px', fontSize: '14px', fontWeight: 700 }}>
                  Cancel
                </button>
                <button type="submit" disabled={savingProfile} className="btn-saas btn-saas-primary btn-saas-rect" style={{ flex: 2, padding: '12px', fontSize: '14px' }}>
                  {savingProfile ? 'Saving...' : 'Save Shop Profile'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* --- INTERACTIVE MAP LOCATION PICKER MODAL FOR MERCHANT --- */}
      {showMapModal && (
        <div style={{ position: 'fixed', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: 'rgba(15, 23, 42, 0.7)', backdropFilter: 'blur(4px)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1100 }}>
          <div style={{ backgroundColor: 'white', padding: '24px', borderRadius: '18px', width: '580px', maxHeight: '92vh', overflowY: 'auto', position: 'relative' }}>
            <button 
              onClick={() => setShowMapModal(false)} 
              style={{ position: 'absolute', top: '20px', right: '20px', width: '32px', height: '32px', backgroundColor: '#F1F5F9', border: 'none', borderRadius: '50%', color: '#64748B', display: 'flex', alignItems: 'center', justifyContent: 'center' }}
            >
              <X size={18} />
            </button>
            
            <h3 style={{ margin: '0 0 6px 0', fontSize: '20px', fontWeight: 800, color: '#0F172A' }}>
              Select Shop Location on Map
            </h3>
            <p style={{ margin: '0 0 16px 0', fontSize: '13px', color: '#64748b' }}>Pick location pin or search store city address (e.g. Salem, Chennai, London)</p>

            <form onSubmit={(e) => { e.preventDefault(); handleMapSearch(mapSearchQuery); setShowSuggestions(false); }} style={{ display: 'grid', gridTemplateColumns: '1fr 130px', gap: '10px', marginBottom: '16px', width: '100%', position: 'relative' }}>
              <div style={{ position: 'relative', width: '100%' }}>
                <input 
                  type="text" 
                  value={mapSearchQuery} 
                  onChange={(e) => handleSearchInputChange(e.target.value)}
                  onFocus={() => { if (suggestions.length > 0) setShowSuggestions(true); }}
                  placeholder="Type location (e.g. Salem, Chennai, London)..." 
                  style={{ width: '100%', height: '42px', padding: '0 14px', borderRadius: '8px', border: '1.5px solid #CBD5E1', fontSize: '14px' }}
                />

                {showSuggestions && suggestions.length > 0 && (
                  <div style={{ position: 'absolute', top: '46px', left: 0, right: 0, backgroundColor: 'white', borderRadius: '10px', boxShadow: '0 10px 25px rgba(0,0,0,0.2)', border: '1px solid #CBD5E1', maxHeight: '230px', overflowY: 'auto', zIndex: 2000, padding: '4px 0' }}>
                    {suggestions.map((item: any, idx: number) => (
                      <div
                        key={idx}
                        onClick={() => {
                          setEditLocation(item.name);
                          setEditAddress(item.address);
                          setEditLatitude(item.lat);
                          setEditLongitude(item.lng);
                          setMapSearchQuery(item.name);
                          setShowSuggestions(false);
                        }}
                        style={{ padding: '10px 14px', borderBottom: idx < suggestions.length - 1 ? '1px solid #F1F5F9' : 'none', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                      >
                        <div style={{ flex: 1, overflow: 'hidden' }}>
                          <div style={{ fontWeight: 700, fontSize: '14px', color: '#0F172A' }}>📍 {item.name}</div>
                          <div style={{ fontSize: '12px', color: '#64748B', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{item.address}</div>
                        </div>
                        <span style={{ fontSize: '10px', padding: '2px 6px', borderRadius: '4px', backgroundColor: '#FFEDD5', color: '#C2410C', fontWeight: 700, marginLeft: '8px' }}>
                          {item.tag}
                        </span>
                      </div>
                    ))}
                  </div>
                )}
              </div>

              <button 
                type="submit" 
                disabled={isGeocoding}
                className="btn-saas btn-saas-primary btn-saas-rect"
                style={{ height: '42px' }}
              >
                {isGeocoding ? 'Searching...' : 'Search'}
              </button>
            </form>

            {searchResults.length > 0 && (
              <div style={{ marginBottom: '14px', display: 'flex', flexDirection: 'column', gap: '6px' }}>
                <div style={{ fontSize: '12px', fontWeight: 700, color: '#F05123' }}>SEARCH RESULTS</div>
                {searchResults.map((res: any, idx: number) => (
                  <div 
                    key={idx}
                    onClick={() => {
                      setEditLocation(res.name);
                      setEditAddress(res.address);
                      setEditLatitude(res.lat);
                      setEditLongitude(res.lng);
                    }}
                    style={{
                      padding: '10px 12px',
                      borderRadius: '8px',
                      border: editLocation === res.name ? '2px solid #F05123' : '1px solid #E2E8F0',
                      backgroundColor: editLocation === res.name ? '#FFF7ED' : '#F8FAFC',
                      cursor: 'pointer',
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center'
                    }}
                  >
                    <div>
                      <div style={{ fontWeight: 700, fontSize: '14px', color: '#0F172A' }}>📍 {res.name}</div>
                      <div style={{ fontSize: '12px', color: '#64748B' }}>{res.address}</div>
                    </div>
                    <span style={{ fontSize: '11px', padding: '2px 6px', borderRadius: '4px', backgroundColor: '#FFEDD5', color: '#C2410C', fontWeight: 700 }}>
                      {res.tag}
                    </span>
                  </div>
                ))}
              </div>
            )}

            <div style={{ position: 'relative', width: '100%', height: '260px', borderRadius: '12px', overflow: 'hidden', marginBottom: '16px', border: '1px solid #CBD5E1', backgroundColor: '#F1F5F9' }}>
              <iframe
                title="Interactive Shop Map"
                width="100%"
                height="100%"
                style={{ border: 0 }}
                src={`https://www.openstreetmap.org/export/embed.html?bbox=${editLongitude - 0.03}%2C${editLatitude - 0.03}%2C${editLongitude + 0.03}%2C${editLatitude + 0.03}&layer=mapnik&marker=${editLatitude}%2C${editLongitude}`}
              />
              <div style={{ position: 'absolute', bottom: '10px', left: '10px', padding: '6px 12px', borderRadius: '20px', backgroundColor: 'rgba(15, 23, 42, 0.88)', color: 'white', fontSize: '12px', fontWeight: 700 }}>
                📍 {editLocation || 'Selected Location'} ({editLatitude.toFixed(4)}, {editLongitude.toFixed(4)})
              </div>
            </div>

            <h4 style={{ margin: '0 0 10px 0', fontSize: '12px', color: '#475569', fontWeight: 700 }}>POPULAR PRESET STORE LOCATIONS</h4>
            <div style={{ display: 'flex', flexDirection: 'column', gap: '8px', marginBottom: '20px' }}>
              {presetLocations.map((item: any, idx: number) => (
                <div 
                  key={idx}
                  onClick={() => {
                    setEditLocation(item.name);
                    setEditAddress(item.address);
                    setEditLatitude(item.lat);
                    setEditLongitude(item.lng);
                  }}
                  style={{
                    padding: '10px 14px',
                    borderRadius: '10px',
                    border: editLocation === item.name ? '2px solid #F05123' : '1px solid #E2E8F0',
                    backgroundColor: editLocation === item.name ? '#FFF7ED' : 'white',
                    cursor: 'pointer',
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center'
                  }}
                >
                  <div>
                    <div style={{ fontWeight: 700, fontSize: '14px', color: '#0F172A' }}>📍 {item.name}</div>
                    <div style={{ fontSize: '12px', color: '#64748B' }}>{item.address}</div>
                  </div>
                  <span style={{ fontSize: '11px', padding: '2px 8px', borderRadius: '6px', backgroundColor: '#F1F5F9', color: '#64748B', fontWeight: 700 }}>
                    {item.tag}
                  </span>
                </div>
              ))}
            </div>

            <button 
              type="button" 
              onClick={() => setShowMapModal(false)}
              className="btn-saas btn-saas-dark btn-saas-rect"
              style={{ width: '100%', padding: '12px', fontSize: '14px' }}
            >
              Confirm Shop Location 📍
            </button>
          </div>
        </div>
      )}

      {/* --- MODAL 4: DEDICATED CONTENT DETAILS (POST / REEL) --- */}
      {showContentDetailsModal && selectedContent && (
        <div style={{
          position: 'fixed',
          top: 0,
          left: 0,
          right: 0,
          bottom: 0,
          backgroundColor: 'rgba(15, 23, 42, 0.65)',
          backdropFilter: 'blur(4px)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          zIndex: 1100,
          padding: '20px'
        }}>
          <div style={{
            backgroundColor: 'white',
            borderRadius: '18px',
            width: '100%',
            maxWidth: '960px',
            maxHeight: '92vh',
            display: 'flex',
            flexDirection: 'column',
            overflow: 'hidden',
            boxShadow: '0 25px 50px -12px rgba(15, 23, 42, 0.3)'
          }}>
            <div style={{
              padding: '18px 24px',
              borderBottom: '1px solid #E2E8F0',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              backgroundColor: '#F8FAFC'
            }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                <span style={{
                  padding: '4px 10px',
                  borderRadius: '6px',
                  fontSize: '11px',
                  fontWeight: 800,
                  backgroundColor: selectedContent.type === 'REEL' ? '#FFEDD5' : '#D1FAE5',
                  color: selectedContent.type === 'REEL' ? '#C2410C' : '#047857'
                }}>
                  {selectedContent.type === 'REEL' ? 'REEL' : 'POST'}
                </span>

                <h2 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: 0 }}>
                  {selectedContent.type === 'REEL' ? 'Reel Details' : 'Post Details'}
                  <span style={{ fontSize: '14px', color: '#64748B', fontWeight: 500, marginLeft: '8px' }}>
                    #{selectedContent.id}
                  </span>
                </h2>

                {(() => {
                  const isAdminUnpub = selectedContent.adminPublished === false || selectedContent.status === 'unpublished_by_admin';
                  const isShopUnpub = !isAdminUnpub && (selectedContent.shopPublished === false || selectedContent.status === 'unpublished_by_shop');
                  return (
                    <span style={{
                      padding: '4px 10px',
                      borderRadius: '20px',
                      fontSize: '11px',
                      fontWeight: 700,
                      backgroundColor: isAdminUnpub ? '#FEE2E2' : isShopUnpub ? '#FEF3C7' : '#DCFCE7',
                      color: isAdminUnpub ? '#991B1B' : isShopUnpub ? '#92400E' : '#166534'
                    }}>
                      {isAdminUnpub ? 'Unpublished by Admin' : isShopUnpub ? 'Unpublished by Shop' : 'Published'}
                    </span>
                  );
                })()}
              </div>

              <button
                onClick={() => {
                  setShowContentDetailsModal(false);
                  setSelectedContent(null);
                }}
                style={{ background: 'none', border: 'none', color: '#64748B', padding: '4px' }}
              >
                <X size={20} />
              </button>
            </div>

            <div style={{ display: 'flex', flex: 1, overflow: 'hidden', flexWrap: 'wrap' }}>
              <div style={{
                width: '360px',
                borderRight: '1px solid #E2E8F0',
                padding: '20px',
                overflowY: 'auto',
                display: 'flex',
                flexDirection: 'column',
                gap: '16px',
                backgroundColor: '#F8FAFC'
              }}>
                <div style={{ borderRadius: '12px', overflow: 'hidden', backgroundColor: '#0F172A', position: 'relative' }}>
                  {selectedContent.type === 'REEL' ? (
                    selectedContent.videoUrl ? (
                      <video
                        controls
                        src={selectedContent.videoUrl}
                        poster={selectedContent.imageUrl}
                        style={{ width: '100%', maxHeight: '260px', display: 'block', backgroundColor: 'black' }}
                      />
                    ) : (
                      <div style={{ height: '200px', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', color: '#94A3B8' }}>
                        <Video size={42} />
                        <span style={{ fontSize: '12px', marginTop: '8px' }}>No video URL found</span>
                      </div>
                    )
                  ) : (
                    <img
                      src={selectedContent.imageUrl || selectedContent.videoUrl || DEFAULT_PLACEHOLDER}
                      alt={selectedContent.caption}
                      style={{ width: '100%', maxHeight: '260px', objectFit: 'contain', display: 'block', backgroundColor: '#F1F5F9' }}
                      onError={(e: any) => { e.target.src = DEFAULT_PLACEHOLDER; }}
                    />
                  )}
                </div>

                <div style={{ backgroundColor: 'white', padding: '14px', borderRadius: '10px', border: '1px solid #E2E8F0' }}>
                  <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase', marginBottom: '6px' }}>
                    Caption &amp; Hashtags
                  </div>
                  <div style={{ fontSize: '13px', color: '#1E293B', lineHeight: 1.5, whiteSpace: 'pre-wrap' }}>
                    {selectedContent.caption || '(No caption provided)'}
                  </div>
                </div>

                <div style={{ backgroundColor: 'white', padding: '14px', borderRadius: '10px', border: '1px solid #E2E8F0', display: 'flex', flexDirection: 'column', gap: '8px' }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '12px' }}>
                    <span style={{ color: '#64748B' }}>Published Date:</span>
                    <strong style={{ color: '#0F172A' }}>{new Date(selectedContent.created_at || Date.now()).toLocaleString()}</strong>
                  </div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '12px' }}>
                    <span style={{ color: '#64748B' }}>Total Swipes:</span>
                    <strong style={{ color: '#7C3AED' }}>
                      {contentSwipesTotal} ({contentSwipes.length} {contentSwipes.length === 1 ? 'user' : 'users'})
                    </strong>
                  </div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '12px' }}>
                    <span style={{ color: '#64748B' }}>Total Shares:</span>
                    <strong style={{ color: '#0F172A' }}>{selectedContent.sharesCount ?? selectedContent.shares ?? 0}</strong>
                  </div>
                  {selectedContent.type === 'REEL' && selectedContent.musicName && (
                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '12px' }}>
                      <span style={{ color: '#64748B' }}>Audio Track:</span>
                      <strong style={{ color: '#0F172A' }}>{selectedContent.musicName}</strong>
                    </div>
                  )}
                </div>

                <div style={{ display: 'flex', gap: '8px', marginTop: 'auto' }}>
                  {(() => {
                    const isAdminUnpub = selectedContent.adminPublished === false || selectedContent.status === 'unpublished_by_admin';
                    return (
                      <button
                        onClick={() => handleTogglePublish(selectedContent)}
                        style={{
                          flex: 1,
                          padding: '9px',
                          backgroundColor: isAdminUnpub ? '#DCFCE7' : '#FEF3C7',
                          color: isAdminUnpub ? '#166534' : '#92400E',
                          border: 'none',
                          borderRadius: '8px',
                          fontSize: '12px',
                          fontWeight: 700,
                          display: 'flex',
                          alignItems: 'center',
                          justifyContent: 'center',
                          gap: '4px'
                        }}
                      >
                        {isAdminUnpub ? <><Eye size={13} /> Publish</> : <><EyeOff size={13} /> Unpublish</>}
                      </button>
                    );
                  })()}
                  <button
                    onClick={() => handleDeleteContent(selectedContent.id)}
                    style={{
                      padding: '9px 14px',
                      backgroundColor: '#FEE2E2',
                      color: '#DC2626',
                      border: 'none',
                      borderRadius: '8px',
                      fontSize: '12px',
                      fontWeight: 700,
                      display: 'flex',
                      alignItems: 'center',
                      gap: '4px'
                    }}
                  >
                    <Trash2 size={13} /> Delete
                  </button>
                </div>
              </div>

              <div style={{ flex: 1, display: 'flex', flexDirection: 'column', overflow: 'hidden', backgroundColor: 'white', minWidth: '300px' }}>
                <div style={{ display: 'flex', borderBottom: '1px solid #E2E8F0', padding: '0 20px', backgroundColor: '#F8FAFC', overflowX: 'auto' }}>
                  <button
                    onClick={() => setContentDetailsTab('swipes')}
                    style={{
                      padding: '14px 18px',
                      backgroundColor: 'transparent',
                      border: 'none',
                      borderBottom: contentDetailsTab === 'swipes' ? '2.5px solid #7C3AED' : '2.5px solid transparent',
                      color: contentDetailsTab === 'swipes' ? '#7C3AED' : '#64748B',
                      fontWeight: 700,
                      fontSize: '13.5px',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '8px',
                      whiteSpace: 'nowrap'
                    }}
                  >
                    <Users size={15} color="#7C3AED" />
                    Swiped Users ({contentSwipes.length})
                  </button>

                  <button
                    onClick={() => setContentDetailsTab('likes')}
                    style={{
                      padding: '14px 18px',
                      backgroundColor: 'transparent',
                      border: 'none',
                      borderBottom: contentDetailsTab === 'likes' ? '2.5px solid #EF4444' : '2.5px solid transparent',
                      color: contentDetailsTab === 'likes' ? '#EF4444' : '#64748B',
                      fontWeight: 700,
                      fontSize: '13.5px',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '8px',
                      whiteSpace: 'nowrap'
                    }}
                  >
                    <Heart size={15} fill={contentDetailsTab === 'likes' ? '#EF4444' : 'none'} color="#EF4444" />
                    Likes ({contentLikesTotal})
                  </button>

                  <button
                    onClick={() => setContentDetailsTab('comments')}
                    style={{
                      padding: '14px 18px',
                      backgroundColor: 'transparent',
                      border: 'none',
                      borderBottom: contentDetailsTab === 'comments' ? '2.5px solid #2563EB' : '2.5px solid transparent',
                      color: contentDetailsTab === 'comments' ? '#2563EB' : '#64748B',
                      fontWeight: 700,
                      fontSize: '13.5px',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '8px',
                      whiteSpace: 'nowrap'
                    }}
                  >
                    <MessageSquare size={15} color="#2563EB" />
                    Comments ({contentCommentsTotal})
                  </button>
                </div>

                {contentDetailsTab === 'swipes' && (
                  <div style={{ flex: 1, padding: '20px', overflowY: 'auto' }}>
                    {/* Summary KPI Row */}
                    <div style={{
                      display: 'grid',
                      gridTemplateColumns: 'repeat(3, minmax(0, 1fr))',
                      gap: '10px',
                      marginBottom: '16px'
                    }}>
                      <div style={{
                        padding: '12px 14px',
                        borderRadius: '10px',
                        backgroundColor: '#F5F3FF',
                        border: '1px solid #EDE9FE'
                      }}>
                        <div style={{ fontSize: '11px', fontWeight: 700, color: '#6D28D9', textTransform: 'uppercase' }}>
                          Total Swipes
                        </div>
                        <div style={{ fontSize: '20px', fontWeight: 800, color: '#4C1D95', marginTop: '2px' }}>
                          {contentSwipesTotal}
                        </div>
                      </div>
                      <div style={{
                        padding: '12px 14px',
                        borderRadius: '10px',
                        backgroundColor: '#EFF6FF',
                        border: '1px solid #DBEAFE'
                      }}>
                        <div style={{ fontSize: '11px', fontWeight: 700, color: '#1D4ED8', textTransform: 'uppercase' }}>
                          Unique Users
                        </div>
                        <div style={{ fontSize: '20px', fontWeight: 800, color: '#1E3A8A', marginTop: '2px' }}>
                          {contentSwipes.length}
                        </div>
                      </div>
                      <div style={{
                        padding: '12px 14px',
                        borderRadius: '10px',
                        backgroundColor: '#ECFDF5',
                        border: '1px solid #D1FAE5'
                      }}>
                        <div style={{ fontSize: '11px', fontWeight: 700, color: '#047857', textTransform: 'uppercase' }}>
                          Deal Swipes
                        </div>
                        <div style={{ fontSize: '20px', fontWeight: 800, color: '#065F46', marginTop: '2px' }}>
                          {contentDealSwipesTotal}
                        </div>
                      </div>
                    </div>

                    {contentSwipesLoading ? (
                      <div style={{ textAlign: 'center', padding: '40px 0', color: '#64748B' }}>
                        <RefreshCw size={24} color="#7C3AED" className="animate-spin" style={{ margin: '0 auto 8px auto' }} />
                        <p style={{ margin: 0, fontSize: '13px' }}>Loading swiped users...</p>
                      </div>
                    ) : contentSwipes.length === 0 ? (
                      <div style={{ textAlign: 'center', padding: '48px 0', color: '#64748B' }}>
                        <Users size={38} color="#CBD5E1" style={{ margin: '0 auto 10px auto' }} />
                        <p style={{ fontWeight: 600, color: '#334155', margin: '0 0 4px 0' }}>No swiped users recorded yet</p>
                        <p style={{ fontSize: '13px', margin: 0 }}>When mobile users watch or swipe this reel, their details will appear here.</p>
                      </div>
                    ) : (
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
                        {contentSwipes.map((swUser: any, idx: number) => (
                          <div
                            key={swUser.id || `${swUser.username}-${idx}`}
                            style={{
                              display: 'flex',
                              alignItems: 'center',
                              justifyContent: 'space-between',
                              padding: '12px 14px',
                              border: '1px solid #E2E8F0',
                              borderRadius: '12px',
                              backgroundColor: '#F8FAFC',
                              gap: '12px'
                            }}
                          >
                            <div style={{ display: 'flex', alignItems: 'center', gap: '12px', minWidth: 0, flex: 1 }}>
                              <img
                                src={swUser.userPhoto || DEFAULT_PLACEHOLDER}
                                alt={swUser.username || 'User'}
                                onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                                style={{
                                  width: '40px',
                                  height: '40px',
                                  borderRadius: '50%',
                                  objectFit: 'cover',
                                  border: '1px solid #E2E8F0',
                                  flexShrink: 0
                                }}
                              />
                              <div style={{ minWidth: 0, flex: 1 }}>
                                <div style={{
                                  fontSize: '13.5px',
                                  fontWeight: 700,
                                  color: '#0F172A',
                                  whiteSpace: 'nowrap',
                                  overflow: 'hidden',
                                  textOverflow: 'ellipsis'
                                }}>
                                  {swUser.username || 'Mobile User'}
                                </div>
                                <div style={{
                                  fontSize: '11.5px',
                                  color: '#64748B',
                                  marginTop: '2px',
                                  display: 'flex',
                                  alignItems: 'center',
                                  gap: '6px',
                                  flexWrap: 'wrap'
                                }}>
                                  <span>@{swUser.username || 'user'}</span>
                                  {swUser.email && <span>• {swUser.email}</span>}
                                  {swUser.phoneNumber && <span>• {swUser.phoneNumber}</span>}
                                </div>
                              </div>
                            </div>

                            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '4px', flexShrink: 0 }}>
                              <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                                <span style={{
                                  padding: '3px 9px',
                                  borderRadius: '999px',
                                  fontSize: '11px',
                                  fontWeight: 700,
                                  backgroundColor: '#EDE9FE',
                                  color: '#6D28D9'
                                }}>
                                  Swiped {swUser.swipeCount || 1} {(swUser.swipeCount || 1) === 1 ? 'time' : 'times'}
                                </span>
                                {(swUser.dealSwipeCount || 0) > 0 && (
                                  <span style={{
                                    padding: '3px 9px',
                                    borderRadius: '999px',
                                    fontSize: '11px',
                                    fontWeight: 700,
                                    backgroundColor: '#DCFCE7',
                                    color: '#15803D'
                                  }}>
                                    Deal Swiped {swUser.dealSwipeCount}x
                                  </span>
                                )}
                              </div>
                              <div style={{ fontSize: '11px', color: '#94A3B8' }}>
                                {swUser.updatedAt ? `Last swiped: ${new Date(swUser.updatedAt).toLocaleString()}` : 'Recently swiped'}
                              </div>
                            </div>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                )}

                {contentDetailsTab === 'likes' && (
                  <div style={{ flex: 1, padding: '20px', overflowY: 'auto' }}>
                    {contentLikesLoading ? (
                      <div style={{ textAlign: 'center', padding: '40px 0', color: '#64748B' }}>
                        <RefreshCw size={24} color="#F05123" className="animate-spin" style={{ margin: '0 auto 8px auto' }} />
                        <p style={{ margin: 0, fontSize: '13px' }}>Loading likes...</p>
                      </div>
                    ) : contentLikes.length === 0 ? (
                      <div style={{ textAlign: 'center', padding: '56px 0', color: '#64748B' }}>
                        <Heart size={38} color="#CBD5E1" style={{ margin: '0 auto 10px auto' }} />
                        <p style={{ fontWeight: 600, color: '#334155', margin: '0 0 4px 0' }}>No likes yet</p>
                        <p style={{ fontSize: '13px', margin: 0 }}>Mobile users haven't liked this item yet.</p>
                      </div>
                    ) : (
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
                        {contentLikes.map((like: any) => (
                          <div key={like.id} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '10px 14px', border: '1px solid #F1F5F9', borderRadius: '10px', backgroundColor: '#F8FAFC' }}>
                            <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                              <img src={like.userPhoto || DEFAULT_PLACEHOLDER} alt="" onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }} style={{ width: '36px', height: '36px', borderRadius: '50%', objectFit: 'cover' }} />
                              <div>
                                <div style={{ fontSize: '13px', fontWeight: 700, color: '#0F172A' }}>{like.name || like.username || 'User'}</div>
                                <div style={{ fontSize: '11px', color: '#64748B' }}>@{like.username || 'user'}</div>
                              </div>
                            </div>
                            <div style={{ fontSize: '11px', color: '#94A3B8' }}>
                              {like.created_at ? new Date(like.created_at).toLocaleString() : 'Liked'}
                            </div>
                          </div>
                        ))}
                        {contentLikesTotalPages > 1 && (
                          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: '12px', paddingTop: '10px', borderTop: '1px solid #F1F5F9' }}>
                            <span style={{ fontSize: '12px', color: '#64748B' }}>Page {contentLikesPage} of {contentLikesTotalPages}</span>
                            <div style={{ display: 'flex', gap: '6px' }}>
                              <button disabled={contentLikesPage <= 1} onClick={() => fetchContentLikes(selectedContent.id, contentLikesPage - 1)} className="btn-saas btn-saas-secondary btn-saas-rect" style={{ padding: '4px 10px', fontSize: '11px' }}>Previous</button>
                              <button disabled={contentLikesPage >= contentLikesTotalPages} onClick={() => fetchContentLikes(selectedContent.id, contentLikesPage + 1)} className="btn-saas btn-saas-secondary btn-saas-rect" style={{ padding: '4px 10px', fontSize: '11px' }}>Next</button>
                            </div>
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                )}

                {contentDetailsTab === 'comments' && (
                  <div style={{ flex: 1, padding: '20px', overflowY: 'auto' }}>
                    {contentCommentsLoading ? (
                      <div style={{ textAlign: 'center', padding: '40px 0', color: '#64748B' }}>
                        <RefreshCw size={24} color="#F05123" className="animate-spin" style={{ margin: '0 auto 8px auto' }} />
                        <p style={{ margin: 0, fontSize: '13px' }}>Loading comments...</p>
                      </div>
                    ) : contentComments.length === 0 ? (
                      <div style={{ textAlign: 'center', padding: '56px 0', color: '#64748B' }}>
                        <MessageSquare size={38} color="#CBD5E1" style={{ margin: '0 auto 10px auto' }} />
                        <p style={{ fontWeight: 600, color: '#334155', margin: '0 0 4px 0' }}>No comments yet</p>
                        <p style={{ fontSize: '13px', margin: 0 }}>User discussions will appear here when they comment.</p>
                      </div>
                    ) : (
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
                        {contentComments.map((comment: any) => (
                          <div key={comment.id} style={{ padding: '12px 14px', border: '1px solid #F1F5F9', borderRadius: '10px', backgroundColor: '#F8FAFC', display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '12px' }}>
                            <div style={{ display: 'flex', gap: '10px', flex: 1 }}>
                              <img src={comment.userPhoto || DEFAULT_PLACEHOLDER} alt="" onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }} style={{ width: '34px', height: '34px', borderRadius: '50%', objectFit: 'cover' }} />
                              <div style={{ flex: 1 }}>
                                <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '4px' }}>
                                  <span style={{ fontSize: '13px', fontWeight: 700, color: '#0F172A' }}>{comment.name || comment.username || 'User'}</span>
                                  <span style={{ fontSize: '11px', color: '#94A3B8' }}>• {comment.created_at ? new Date(comment.created_at).toLocaleString() : 'Recent'}</span>
                                </div>
                                <div style={{ fontSize: '13px', color: '#334155' }}>{comment.commentText}</div>
                              </div>
                            </div>
                            <button
                              onClick={() => handleDeleteComment(comment.id, selectedContent.id)}
                              className="btn-saas btn-saas-danger-soft btn-saas-rect"
                              style={{ padding: '5px 10px', fontSize: '11px' }}
                            >
                              <Trash2 size={12} /> Delete
                            </button>
                          </div>
                        ))}
                        {contentCommentsTotalPages > 1 && (
                          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: '12px', paddingTop: '10px', borderTop: '1px solid #F1F5F9' }}>
                            <span style={{ fontSize: '12px', color: '#64748B' }}>Page {contentCommentsPage} of {contentCommentsTotalPages}</span>
                            <div style={{ display: 'flex', gap: '6px' }}>
                              <button disabled={contentCommentsPage <= 1} onClick={() => fetchContentComments(selectedContent.id, contentCommentsPage - 1)} className="btn-saas btn-saas-secondary btn-saas-rect" style={{ padding: '4px 10px', fontSize: '11px' }}>Previous</button>
                              <button disabled={contentCommentsPage >= contentCommentsTotalPages} onClick={() => fetchContentComments(selectedContent.id, contentCommentsPage + 1)} className="btn-saas btn-saas-secondary btn-saas-rect" style={{ padding: '4px 10px', fontSize: '11px' }}>Next</button>
                            </div>
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                )}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* --- MODAL 5: DELETE SHOP CONFIRMATION --- */}
      {showDeleteShopModal && (
        <div style={{
          position: 'fixed',
          top: 0,
          left: 0,
          right: 0,
          bottom: 0,
          backgroundColor: 'rgba(15, 23, 42, 0.72)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          zIndex: 1200,
          padding: '20px',
          backdropFilter: 'blur(4px)'
        }}>
          <div style={{
            backgroundColor: 'white',
            borderRadius: '18px',
            width: '100%',
            maxWidth: '460px',
            padding: '28px',
            boxShadow: '0 25px 50px -12px rgba(0, 0, 0, 0.35)',
            border: '1px solid #FEE2E2',
            position: 'relative'
          }}>
            <button
              onClick={() => setShowDeleteShopModal(false)}
              disabled={isDeletingShop}
              style={{ position: 'absolute', top: '18px', right: '18px', background: 'none', border: 'none', color: '#64748B' }}
            >
              <X size={20} />
            </button>

            <div style={{ width: '56px', height: '56px', borderRadius: '50%', backgroundColor: '#FEE2E2', display: 'flex', alignItems: 'center', justifyContent: 'center', margin: '0 auto 16px auto', color: '#DC2626' }}>
              <AlertTriangle size={28} />
            </div>

            <h3 style={{ fontSize: '20px', fontWeight: 800, color: '#0F172A', textAlign: 'center', margin: '0 0 8px 0' }}>
              Delete Merchant Shop?
            </h3>

            <p style={{ fontSize: '14px', color: '#64748B', textAlign: 'center', lineHeight: 1.5, margin: '0 0 18px 0' }}>
              Are you sure you want to permanently delete <strong style={{ color: '#0F172A' }}>{merchant?.username || 'this merchant'}</strong> (ID #{merchantId})?
            </p>

            <div style={{ backgroundColor: '#FEF2F2', border: '1px solid #FCA5A5', borderRadius: '10px', padding: '12px 14px', fontSize: '12.5px', color: '#991B1B', lineHeight: 1.5, marginBottom: '22px' }}>
              ⚠️ <strong>Warning:</strong> This action cannot be undone. All <strong>{reels?.length || 0} reels</strong>, <strong>{posts?.length || 0} posts</strong>, likes, comments, and follower connections will be permanently deleted.
            </div>

            <div style={{ display: 'flex', gap: '12px' }}>
              <button
                type="button"
                disabled={isDeletingShop}
                onClick={() => setShowDeleteShopModal(false)}
                style={{ flex: 1, padding: '11px', backgroundColor: '#F1F5F9', color: '#475569', border: 'none', borderRadius: '10px', fontWeight: 700, fontSize: '14px' }}
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={isDeletingShop}
                onClick={handleDeleteShop}
                style={{ flex: 1.2, padding: '11px', backgroundColor: '#DC2626', color: 'white', border: 'none', borderRadius: '10px', fontWeight: 700, fontSize: '14px', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '8px' }}
              >
                {isDeletingShop ? <><RefreshCw size={15} className="animate-spin" /> Deleting...</> : <><Trash2 size={15} /> Yes, Delete Shop</>}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* --- MODAL 6: SUSPEND / DEACTIVATE SHOP ACCOUNT MODAL --- */}
      {showStatusModal && (
        <div style={{
          position: 'fixed',
          top: 0,
          left: 0,
          right: 0,
          bottom: 0,
          backgroundColor: 'rgba(15, 23, 42, 0.72)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          zIndex: 1200,
          padding: '20px',
          backdropFilter: 'blur(4px)'
        }}>
          <div style={{
            backgroundColor: 'white',
            borderRadius: '18px',
            width: '100%',
            maxWidth: '480px',
            padding: '28px',
            boxShadow: '0 25px 50px -12px rgba(0, 0, 0, 0.35)',
            position: 'relative'
          }}>
            <button
              onClick={() => setShowStatusModal(false)}
              disabled={isUpdatingStatus}
              style={{ position: 'absolute', top: '18px', right: '18px', background: 'none', border: 'none', color: '#64748B' }}
            >
              <X size={20} />
            </button>

            <div style={{
              width: '56px',
              height: '56px',
              borderRadius: '50%',
              backgroundColor: targetStatus === 'suspended' ? '#FEF3C7' : '#FEE2E2',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              margin: '0 auto 16px auto',
              color: targetStatus === 'suspended' ? '#D97706' : '#DC2626'
            }}>
              <AlertTriangle size={28} />
            </div>

            <h3 style={{ fontSize: '20px', fontWeight: 800, color: '#0F172A', textAlign: 'center', margin: '0 0 8px 0' }}>
              {targetStatus === 'suspended' ? 'Suspend Shop Account' : 'Deactivate Shop Account'}
            </h3>

            <p style={{ fontSize: '13.5px', color: '#64748B', textAlign: 'center', margin: '0 0 16px 0' }}>
              Update account status for <strong style={{ color: '#0F172A' }}>{merchant?.username}</strong> (ID #{merchantId}).
            </p>

            <div style={{ marginBottom: '18px' }}>
              <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>
                Reason for {targetStatus === 'suspended' ? 'Suspension' : 'Deactivation'} (optional)
              </label>
              <textarea
                value={statusReasonInput}
                onChange={(e) => setStatusReasonInput(e.target.value)}
                placeholder="Enter a reason to display to the shop owner..."
                rows={3}
                style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }}
              />
            </div>

            <div style={{ display: 'flex', gap: '12px' }}>
              <button
                type="button"
                disabled={isUpdatingStatus}
                onClick={() => setShowStatusModal(false)}
                style={{ flex: 1, padding: '11px', backgroundColor: '#F1F5F9', color: '#475569', border: 'none', borderRadius: '10px', fontWeight: 700 }}
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={isUpdatingStatus}
                onClick={handleConfirmStatusChange}
                style={{
                  flex: 1.3,
                  padding: '11px',
                  backgroundColor: targetStatus === 'suspended' ? '#D97706' : '#DC2626',
                  color: 'white',
                  border: 'none',
                  borderRadius: '10px',
                  fontWeight: 700
                }}
              >
                {isUpdatingStatus ? 'Saving...' : (targetStatus === 'suspended' ? 'Confirm Suspension' : 'Confirm Deactivation')}
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  );
}
