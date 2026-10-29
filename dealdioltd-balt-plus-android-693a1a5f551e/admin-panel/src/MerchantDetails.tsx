import React, { useState, useEffect, useRef } from 'react';
import axios from 'axios';
import { 
  ArrowLeft, Store, Users, Video, Image as ImageIcon, Heart, MessageSquare, 
  MapPin, Globe, Clock, ShieldCheck, Plus, Pencil, Trash2, 
  Eye, EyeOff, Upload, AlertCircle, AlertTriangle, CheckCircle, RefreshCw, ExternalLink, X,
  Search, ChevronLeft, ChevronRight, Calendar, MoreVertical, MoreHorizontal, Camera, Play, Phone, Mail
} from 'lucide-react';

import { parseOpeningHoursToSchedule } from './WeeklyHoursEditor';
import { MerchantDetailsModals } from './MerchantDetailsModals';

const API_BASE = window.location.origin.includes('localhost:5173')
  ? 'http://localhost:3001/api'
  : (window.location.origin.includes('localhost')
      ? `${window.location.origin}/api`
      : '/api');

interface MerchantDetailsProps {
  merchantId: number;
  token: string;
  onBack: () => void;
  onUpdated?: () => void;
}

function parseBioMetadata(rawBio: string) {
  if (!rawBio) return { bio: '', category: '', website: '', email: '', coverImage: '' };
  let bio = rawBio;
  let category = '';
  let website = '';
  let email = '';
  let coverImage = '';

  const extractMarkerVal = (text: string, markers: string[]) => {
    for (const m of markers) {
      const idx = text.indexOf(m);
      if (idx >= 0) {
        const start = idx + m.length;
        let end = text.indexOf('\n', start);
        if (end < 0) end = text.length;
        const val = text.substring(start, end).trim();
        if (val) return val;
      }
    }
    return '';
  };

  const catMarkers = ['[CAT]', '§CAT§', '||CAT||', ' CAT '];
  const webMarkers = ['[WEB]', '§WEB§', '||WEB||', ' WEB '];
  const emaMarkers = ['[EMA]', '§EMA§', '||EMA||', ' EMA '];
  const covMarkers = ['[COV]', '§COV§', '||COV||', ' COV '];

  let firstDelimIdx = rawBio.length;
  for (const markers of [catMarkers, webMarkers, emaMarkers, covMarkers]) {
    for (const m of markers) {
      const idx = rawBio.indexOf(m);
      if (idx >= 0 && idx < firstDelimIdx) {
        firstDelimIdx = idx;
      }
    }
  }

  bio = rawBio.substring(0, firstDelimIdx).trim();
  category = extractMarkerVal(rawBio, catMarkers);
  website = extractMarkerVal(rawBio, webMarkers);
  email = extractMarkerVal(rawBio, emaMarkers);
  coverImage = extractMarkerVal(rawBio, covMarkers);

  return { bio, category, website, email, coverImage };
}

export function MerchantDetailsView({ merchantId, token, onBack, onUpdated }: MerchantDetailsProps) {
  const [data, setData] = useState<any>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [activeSubTab, setActiveSubTab] = useState<'reels' | 'posts' | 'followers' | 'comments' | 'settings'>('reels');
  const [showLoginDetails, setShowLoginDetails] = useState(false);
  const [openMenuCardId, setOpenMenuCardId] = useState<number | null>(null);
  const [reelSearchQuery, setReelSearchQuery] = useState('');
  const [reelStatusFilter, setReelStatusFilter] = useState<'all' | 'published' | 'unpublished'>('all');
  const [shopDetailsMiniTab, setShopDetailsMiniTab] = useState<'location' | 'hours' | 'social'>('location');

  // Media upload indicators
  const [isUploadingCover, setIsUploadingCover] = useState(false);
  const [isUploadingAvatar, setIsUploadingAvatar] = useState(false);

  // Modals
  const [showAddContentModal, setShowAddContentModal] = useState(false);
  const [showEditContentModal, setShowEditContentModal] = useState(false);
  const [showEditProfileModal, setShowEditProfileModal] = useState(false);
  const [editingContent, setEditingContent] = useState<any>(null);

  // Dedicated Content Details Modal state (Post & Reel)
  const [showContentDetailsModal, setShowContentDetailsModal] = useState(false);
  const [selectedContent, setSelectedContent] = useState<any>(null);
  const [contentDetailsTab, setContentDetailsTab] = useState<'swipes' | 'likes' | 'comments'>('swipes');

  const [contentSwipes, setContentSwipes] = useState<any[]>([]);
  const [contentSwipesTotal, setContentSwipesTotal] = useState(0);
  const [contentDealSwipesTotal, setContentDealSwipesTotal] = useState(0);
  const [contentSwipesLoading, setContentSwipesLoading] = useState(false);

  const [contentLikes, setContentLikes] = useState<any[]>([]);
  const [contentLikesTotal, setContentLikesTotal] = useState(0);
  const [contentLikesPage, setContentLikesPage] = useState(1);
  const [contentLikesTotalPages, setContentLikesTotalPages] = useState(1);
  const [contentLikesLoading, setContentLikesLoading] = useState(false);

  const [contentComments, setContentComments] = useState<any[]>([]);
  const [contentCommentsTotal, setContentCommentsTotal] = useState(0);
  const [contentCommentsPage, setContentCommentsPage] = useState(1);
  const [contentCommentsTotalPages, setContentCommentsTotalPages] = useState(1);
  const [contentCommentsLoading, setContentCommentsLoading] = useState(false);

  // Comments Moderation Tab state
  const [commentFilterType, setCommentFilterType] = useState<'ALL' | 'POST' | 'REEL'>('ALL');
  const [commentSearch, setCommentSearch] = useState('');
  const [modComments, setModComments] = useState<any[]>([]);
  const [modCommentsTotal, setModCommentsTotal] = useState(0);
  const [modCommentsPage, setModCommentsPage] = useState(1);
  const [modCommentsTotalPages, setModCommentsTotalPages] = useState(1);
  const [modCommentsLoading, setModCommentsLoading] = useState(false);

  // New Content form state
  const [contentType, setContentType] = useState<'REEL' | 'POST'>('REEL');
  const [contentCaption, setContentCaption] = useState('');
  const [contentVideoUrl, setContentVideoUrl] = useState('');
  const [contentImageUrl, setContentImageUrl] = useState('');
  const [contentMusicName, setContentMusicName] = useState('Original Audio');
  const [contentIsPublished, setContentIsPublished] = useState(true);
  const [isUploadingMedia, setIsUploadingMedia] = useState(false);

  // Edit Profile form state
  const [editShopId, setEditShopId] = useState('');
  const [editIsRewardEnabled, setEditIsRewardEnabled] = useState(true);
  const [editUsername, setEditUsername] = useState('');
  const [editEmail, setEditEmail] = useState('');
  const [editPassword, setEditPassword] = useState('');
  const [editPhone, setEditPhone] = useState('');
  const [editBio, setEditBio] = useState('');
  const [editCategory, setEditCategory] = useState('');
  const [editWebsite, setEditWebsite] = useState('');
  const [editAddress, setEditAddress] = useState('');
  const [editLocation, setEditLocation] = useState('');
  const [editLatitude, setEditLatitude] = useState(51.5074);
  const [editLongitude, setEditLongitude] = useState(-0.1278);
  const [editOpeningHours, setEditOpeningHours] = useState('');
  const [editUserPhoto, setEditUserPhoto] = useState('');
  const [editCoverImage, setEditCoverImage] = useState('');
  const [editStatus, setEditStatus] = useState('active');
  const [editStatusReason, setEditStatusReason] = useState('');
  const [editIsVerified, setEditIsVerified] = useState(false);
  const [savingProfile, setSavingProfile] = useState(false);

  // Account Status Modal (Suspend / Deactivate with reason)
  const [showStatusModal, setShowStatusModal] = useState(false);
  const [targetStatus, setTargetStatus] = useState<'active' | 'suspended' | 'deactivated'>('suspended');
  const [statusReasonInput, setStatusReasonInput] = useState('');
  const [isUpdatingStatus, setIsUpdatingStatus] = useState(false);

  // Hidden input refs for reliable file selection
  const coverFileRef = useRef<HTMLInputElement>(null);
  const avatarFileRef = useRef<HTMLInputElement>(null);
  const modalCoverFileRef = useRef<HTMLInputElement>(null);
  const modalAvatarFileRef = useRef<HTMLInputElement>(null);

  // Map Picker State for Merchant
  const [showMapModal, setShowMapModal] = useState(false);
  const [mapSearchQuery, setMapSearchQuery] = useState('');
  const [isGeocoding, setIsGeocoding] = useState(false);
  const [searchResults, setSearchResults] = useState<any[]>([]);
  const [suggestions, setSuggestions] = useState<any[]>([]);
  const [showSuggestions, setShowSuggestions] = useState(false);

  const presetLocations = [
    { name: 'Lakshmi Towers', address: "Director's Colony, Kodambakkam, Chennai", lat: 13.0527, lng: 80.2233, tag: 'Near You' },
    { name: 'Balt Rewards (Park Rd)', address: '18-20, Park Rd, London, N8 8TD', lat: 51.5833, lng: -0.1167, tag: 'Popular' },
    { name: 'Balt Express (High St)', address: '42 High Street, London, N8 7NX', lat: 51.5890, lng: -0.1120, tag: 'Express' },
    { name: 'Balt Superstore (Broadway)', address: '105 Broadway, Crouch End, London', lat: 51.5780, lng: -0.1240, tag: 'Superstore' },
  ];

  const handleSearchInputChange = async (val: string) => {
    setMapSearchQuery(val);
    if (val.trim().length >= 2) {
      setShowSuggestions(true);
      try {
        const res = await fetch(`https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(val)}&format=json&addressdetails=1&limit=5`);
        if (res.ok) {
          const data = await res.json();
          if (Array.isArray(data)) {
            const parsed = data.map((item: any) => {
              const displayStr = item.display_name || '';
              const parts = displayStr.split(',');
              return {
                name: parts[0]?.trim() || val,
                address: parts.slice(1, 4).join(',').trim() || displayStr,
                lat: parseFloat(item.lat),
                lng: parseFloat(item.lon),
                tag: item.type ? item.type.toUpperCase() : 'LOCATION',
              };
            });
            setSuggestions(parsed);
            return;
          }
        }
      } catch (_) {}
    } else {
      setSuggestions([]);
      setShowSuggestions(false);
    }
  };

  const handleMapSearch = async (query: string) => {
    if (!query.trim()) return;
    setIsGeocoding(true);
    try {
      const response = await fetch(`https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(query)}&format=json&addressdetails=1&limit=5`);
      if (response.ok) {
        const data = await response.json();
        if (Array.isArray(data) && data.length > 0) {
          const parsed = data.map((item: any) => {
            const displayStr = item.display_name || '';
            const parts = displayStr.split(',');
            return {
              name: parts[0]?.trim() || query,
              address: parts.slice(1, 4).join(',').trim() || displayStr,
              lat: parseFloat(item.lat),
              lng: parseFloat(item.lon),
              tag: item.type ? item.type.toUpperCase() : 'LOCATION',
            };
          });
          setSearchResults(parsed);
          setEditLocation(parsed[0].name);
          setEditAddress(parsed[0].address);
          setEditLatitude(parsed[0].lat);
          setEditLongitude(parsed[0].lng);
          setIsGeocoding(false);
          return;
        }
      }
    } catch (err) {
      console.error("Geocoding failed:", err);
    }
    setEditLocation(query.trim());
    setEditAddress(`${query.trim()}, Verified Location`);
    setIsGeocoding(false);
  };

  const openEditProfileModal = () => {
    if (data?.merchant) {
      const m = data.merchant;
      const pb = parseBioMetadata(m.bio || '');
      setEditUsername(m.username || '');
      setEditEmail(m.email || pb.email || '');
      setEditPassword('');
      setEditPhone(m.phoneNumber || '');
      setEditBio(pb.bio || m.bio || '');
      setEditCategory(m.category || pb.category || 'Restaurant & Cafe');
      setEditWebsite(m.website || pb.website || '');
      setEditAddress(m.address || '');
      setEditLocation(m.location || '');
      setEditLatitude(m.latitude !== null && m.latitude !== undefined && !isNaN(Number(m.latitude)) ? Number(m.latitude) : 51.5074);
      setEditLongitude(m.longitude !== null && m.longitude !== undefined && !isNaN(Number(m.longitude)) ? Number(m.longitude) : -0.1278);
      setEditOpeningHours(m.openingHours || 'Mon - Sun: 10:00 AM - 11:00 PM');
      setEditUserPhoto(m.userPhoto || '');
      setEditCoverImage(m.coverImage || pb.coverImage || '');
      setEditStatus(m.status || 'active');
      setEditStatusReason(m.statusReason || '');
      setEditIsVerified(!!m.isVerified);
    }
    setShowEditProfileModal(true);
  };

  // Delete Shop state & handler
  const [showDeleteShopModal, setShowDeleteShopModal] = useState(false);
  const [isDeletingShop, setIsDeletingShop] = useState(false);

  const handleDeleteShop = async () => {
    try {
      setIsDeletingShop(true);
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.delete(`${API_BASE}/admin/merchants/${merchantId}`, config);
      setIsDeletingShop(false);
      setShowDeleteShopModal(false);
      alert(`Shop "${data?.merchant?.username || merchantId}" has been deleted successfully.`);
      if (onUpdated) onUpdated();
      onBack();
    } catch (err: any) {
      console.error('Failed to delete shop:', err);
      setIsDeletingShop(false);
      alert(err.response?.data?.message || err.response?.data?.error || 'Failed to delete shop. Please try again.');
    }
  };

  const fetchMerchantDetails = async (silent = false) => {
    if (!silent) setLoading(true);
    setError('');
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const res = await axios.get(`${API_BASE}/admin/merchants/${merchantId}`, config);
      setData(res.data);
      if (res.data?.merchant && !showEditProfileModal) {
        const m = res.data.merchant;
        const pb = parseBioMetadata(m.bio || '');
        setEditShopId(m.shopId ? String(m.shopId) : '');
        setEditIsRewardEnabled(m.isRewardEnabled !== false);
        setEditUsername(m.username || '');
        setEditEmail(m.email || pb.email || '');
        setEditPhone(m.phoneNumber || '');
        setEditBio(pb.bio || m.bio || '');
        setEditCategory(m.category || pb.category || 'Restaurant & Cafe');
        setEditWebsite(m.website || pb.website || '');
        setEditAddress(m.address || '');
        setEditLocation(m.location || '');
        setEditOpeningHours(m.openingHours || 'Mon - Sun: 10:00 AM - 11:00 PM');
        setEditUserPhoto(m.userPhoto || '');
        setEditCoverImage(m.coverImage || m.cover || pb.coverImage || '');
        setEditStatus(m.status || 'active');
        setEditIsVerified(!!m.isVerified);
      }
    } catch (err: any) {
      if (!silent) setError(err.response?.data?.error || 'Failed to load merchant details');
    } finally {
      if (!silent) setLoading(false);
    }
  };

  useEffect(() => {
    fetchMerchantDetails();
  }, [merchantId]);

  // Handle Image / File upload helper
  const handleFileUpload = async (file: File, target: 'cover' | 'photo' | 'content-img' | 'content-video') => {
    if (target === 'cover') setIsUploadingCover(true);
    else if (target === 'photo') setIsUploadingAvatar(true);
    else setIsUploadingMedia(true);

    try {
      const reader = new FileReader();
      reader.onload = async () => {
        try {
          const base64Data = reader.result as string;
          const config = { headers: { Authorization: `Bearer ${token}` } };
          const uploadRes = await axios.post(`${API_BASE}/admin/upload`, {
            base64Data,
            fileName: file.name,
            mimeType: file.type
          }, config);

          const uploadedUrl = uploadRes.data.url;
          if (target === 'cover') {
            setEditCoverImage(uploadedUrl);
            setData((prev: any) => prev ? ({
              ...prev,
              merchant: {
                ...prev.merchant,
                coverImage: uploadedUrl,
                cover: uploadedUrl
              }
            }) : prev);
            if (!showEditProfileModal) {
              await quickUpdateMerchant({ coverImage: uploadedUrl });
            }
          } else if (target === 'photo') {
            setEditUserPhoto(uploadedUrl);
            setData((prev: any) => prev ? ({
              ...prev,
              merchant: {
                ...prev.merchant,
                userPhoto: uploadedUrl
              }
            }) : prev);
            if (!showEditProfileModal) {
              await quickUpdateMerchant({ userPhoto: uploadedUrl });
            }
          } else if (target === 'content-img') {
            setContentImageUrl(uploadedUrl);
          } else if (target === 'content-video') {
            setContentVideoUrl(uploadedUrl);
          }
        } catch (innerErr: any) {
          console.error('File upload server error:', innerErr);
          alert(innerErr.response?.data?.error || 'Failed to upload file to server');
        } finally {
          setIsUploadingCover(false);
          setIsUploadingAvatar(false);
          setIsUploadingMedia(false);
        }
      };
      reader.onerror = () => {
        alert('Failed to read file');
        setIsUploadingCover(false);
        setIsUploadingAvatar(false);
        setIsUploadingMedia(false);
      };
      reader.readAsDataURL(file);
    } catch (err) {
      console.error('File upload error:', err);
      alert('Failed to upload file');
      setIsUploadingCover(false);
      setIsUploadingAvatar(false);
      setIsUploadingMedia(false);
    }
  };

  const quickUpdateMerchant = async (fields: any) => {
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.put(`${API_BASE}/admin/merchants/${merchantId}`, fields, config);
      await fetchMerchantDetails(true);
      if (onUpdated) onUpdated();
    } catch (err: any) {
      console.error('Quick update error:', err);
      alert(err.response?.data?.error || 'Failed to save merchant update');
    }
  };

  const handleOpenStatusModal = (status: 'suspended' | 'deactivated') => {
    setTargetStatus(status);
    setStatusReasonInput(data?.merchant?.statusReason || '');
    setShowStatusModal(true);
  };

  const handleReactivateAccount = async () => {
    const shopName = data?.merchant?.username || 'this shop';
    if (!window.confirm(`Are you sure you want to reactivate the shop account for "${shopName}"? The shop will immediately be able to log in and publish content.`)) {
      return;
    }
    try {
      setIsUpdatingStatus(true);
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.put(`${API_BASE}/admin/merchants/${merchantId}/status`, {
        status: 'active'
      }, config);
      await fetchMerchantDetails();
      if (onUpdated) onUpdated();
    } catch (err: any) {
      alert(err.response?.data?.error || 'Failed to reactivate account');
    } finally {
      setIsUpdatingStatus(false);
    }
  };

  const handleConfirmStatusChange = async () => {
    try {
      setIsUpdatingStatus(true);
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.put(`${API_BASE}/admin/merchants/${merchantId}/status`, {
        status: targetStatus,
        reason: statusReasonInput.trim()
      }, config);
      setShowStatusModal(false);
      await fetchMerchantDetails();
      if (onUpdated) onUpdated();
    } catch (err: any) {
      alert(err.response?.data?.error || 'Failed to update account status');
    } finally {
      setIsUpdatingStatus(false);
    }
  };

  const handleStatusChange = async (newStatus: string) => {
    if (newStatus === 'active') {
      await handleReactivateAccount();
    } else if (newStatus === 'suspended' || newStatus === 'deactivated') {
      handleOpenStatusModal(newStatus as 'suspended' | 'deactivated');
    }
  };

  const handleSaveProfile = async (e: React.FormEvent) => {
    e.preventDefault();
    setSavingProfile(true);
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const payload: any = {
        shopId: editShopId.trim() ? editShopId.trim() : null,
        isRewardEnabled: editIsRewardEnabled,
        username: editUsername,
        email: editEmail,
        phoneNumber: editPhone,
        bio: editBio,
        category: editCategory,
        website: editWebsite,
        address: editAddress,
        location: editLocation,
        latitude: editLatitude,
        longitude: editLongitude,
        openingHours: editOpeningHours,
        userPhoto: editUserPhoto,
        coverImage: editCoverImage,
        status: editStatus,
        reason: editStatus !== 'active' ? editStatusReason.trim() : null,
        isVerified: editIsVerified
      };
      if (editPassword && editPassword.trim().length > 0) {
        payload.password = editPassword.trim();
      }
      await axios.put(`${API_BASE}/admin/merchants/${merchantId}`, payload, config);
      setShowEditProfileModal(false);
      fetchMerchantDetails();
      if (onUpdated) onUpdated();
      alert('Shop profile saved successfully!');
    } catch (err: any) {
      alert(err.response?.data?.error || 'Failed to save shop profile');
    } finally {
      setSavingProfile(false);
    }
  };

  const handleCreateContent = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.post(`${API_BASE}/admin/merchants/${merchantId}/content`, {
        type: contentType,
        caption: contentCaption,
        videoUrl: contentType === 'REEL' ? (contentVideoUrl || 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4') : null,
        imageUrl: contentImageUrl || null,
        musicName: contentMusicName,
        isPublished: contentIsPublished,
        status: contentIsPublished ? 'published' : 'unpublished'
      }, config);

      setShowAddContentModal(false);
      setContentCaption('');
      setContentVideoUrl('');
      setContentImageUrl('');
      fetchMerchantDetails();
      alert(`${contentType === 'REEL' ? 'Reel' : 'Post'} created successfully!`);
    } catch (err: any) {
      alert(err.response?.data?.error || 'Failed to create content');
    }
  };

  const handleTogglePublish = async (contentItem: any) => {
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const currentAdminPub = contentItem.adminPublished !== false && contentItem.status !== 'unpublished_by_admin';
      const nextAdminPub = !currentAdminPub;

      const confirmMsg = nextAdminPub
        ? 'Publish this content? It will become publicly visible according to the shop owner\'s publish settings.'
        : 'Are you sure you want to unpublish this content? The shop owner will see "Unpublished by Admin" and will not be able to republish it until you allow it.';

      if (!window.confirm(confirmMsg)) return;

      const res = await axios.put(`${API_BASE}/admin/content/${contentItem.id}/publish-status`, {
        adminPublished: nextAdminPub,
        reason: nextAdminPub ? null : 'Unpublished by Admin'
      }, config);

      const updated = res.data?.content || {
        ...contentItem,
        adminPublished: nextAdminPub,
        isPublished: nextAdminPub && (contentItem.shopPublished !== false),
        status: !nextAdminPub ? 'unpublished_by_admin' : (contentItem.shopPublished === false ? 'unpublished_by_shop' : 'published')
      };

      if (selectedContent && selectedContent.id === contentItem.id) {
        setSelectedContent({
          ...selectedContent,
          ...updated
        });
      }
      fetchMerchantDetails();
    } catch (err: any) {
      alert(err.response?.data?.error || err.response?.data?.message || 'Failed to update publish status');
    }
  };

  const handleDeleteContent = async (contentId: number) => {
    if (!window.confirm('Are you sure you want to delete this content item?')) return;
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.delete(`${API_BASE}/admin/content/${contentId}`, config);
      if (selectedContent && selectedContent.id === contentId) {
        setShowContentDetailsModal(false);
        setSelectedContent(null);
      }
      fetchMerchantDetails();
    } catch (err) {
      alert('Failed to delete content');
    }
  };

  const handleSaveEditContent = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingContent) return;
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.put(`${API_BASE}/admin/content/${editingContent.id}`, {
        caption: editingContent.caption,
        imageUrl: editingContent.imageUrl,
        videoUrl: editingContent.videoUrl,
        musicName: editingContent.musicName,
        isPublished: editingContent.isPublished,
        status: editingContent.isPublished ? 'published' : 'unpublished'
      }, config);
      setShowEditContentModal(false);
      if (selectedContent && selectedContent.id === editingContent.id) {
        setSelectedContent({ ...selectedContent, ...editingContent });
      }
      setEditingContent(null);
      fetchMerchantDetails();
    } catch (err) {
      alert('Failed to update content');
    }
  };

  // Fetch paginated likes for a specific post/reel
  const fetchContentLikes = async (contentId: number, page: number = 1) => {
    setContentLikesLoading(true);
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const res = await axios.get(`${API_BASE}/admin/content/${contentId}/likes?page=${page}&limit=12`, config);
      setContentLikes(res.data.likes || []);
      setContentLikesTotal(res.data.totalLikes || 0);
      setContentLikesPage(res.data.page || 1);
      setContentLikesTotalPages(res.data.totalPages || 1);
    } catch (err) {
      console.error('Fetch content likes error:', err);
    } finally {
      setContentLikesLoading(false);
    }
  };

  // Fetch paginated comments for a specific post/reel
  const fetchContentComments = async (contentId: number, page: number = 1) => {
    setContentCommentsLoading(true);
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const res = await axios.get(`${API_BASE}/admin/content/${contentId}/comments?page=${page}&limit=12`, config);
      setContentComments(res.data.comments || []);
      setContentCommentsTotal(res.data.totalComments || 0);
      setContentCommentsPage(res.data.page || 1);
      setContentCommentsTotalPages(res.data.totalPages || 1);
    } catch (err) {
      console.error('Fetch content comments error:', err);
    } finally {
      setContentCommentsLoading(false);
    }
  };

  // Fetch swiped users for a specific post/reel
  const fetchContentSwipes = async (contentId: number, fallbackItem?: any) => {
    setContentSwipesLoading(true);
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      try {
        const res = await axios.get(`${API_BASE}/admin/content/${contentId}/swipes`, config);
        const list = res.data.swipedUsers || [];
        setContentSwipes(list);
        setContentSwipesTotal(res.data.totalSwipes ?? (fallbackItem?.swipesCount || parseInt(fallbackItem?.swipes, 10) || 0));
        setContentDealSwipesTotal(res.data.totalDealSwipes ?? list.reduce((acc: number, u: any) => acc + (parseInt(u.dealSwipeCount, 10) || 0), 0));
        setContentSwipesLoading(false);
        return;
      } catch (_) {}

      // Fallback to public swipe endpoint
      const pubRes = await axios.get(`${API_BASE}/reels/${contentId}/swipe`);
      const list = pubRes.data.swipedUsers || [];
      setContentSwipes(list);
      setContentSwipesTotal(pubRes.data.swipesCount ?? (parseInt(pubRes.data.swipes, 10) || 0));
      setContentDealSwipesTotal(list.reduce((acc: number, u: any) => acc + (parseInt(u.dealSwipeCount, 10) || 0), 0));
    } catch (err) {
      console.error('Fetch content swipes error:', err);
      const fallbackList = Array.isArray(fallbackItem?.swipedUsers) ? fallbackItem.swipedUsers : [];
      setContentSwipes(fallbackList);
      setContentSwipesTotal(fallbackItem?.swipesCount || parseInt(fallbackItem?.swipes, 10) || 0);
      setContentDealSwipesTotal(fallbackList.reduce((acc: number, u: any) => acc + (parseInt(u.dealSwipeCount, 10) || 0), 0));
    } finally {
      setContentSwipesLoading(false);
    }
  };

  // Open dedicated post / reel details modal
  const openContentDetails = (item: any) => {
    setSelectedContent(item);
    setShowContentDetailsModal(true);
    setContentDetailsTab('swipes');
    if (Array.isArray(item.swipedUsers)) {
      setContentSwipes(item.swipedUsers);
      setContentSwipesTotal(item.swipesCount || parseInt(item.swipes, 10) || 0);
      setContentDealSwipesTotal(item.swipedUsers.reduce((acc: number, u: any) => acc + (parseInt(u.dealSwipeCount, 10) || 0), 0));
    } else {
      setContentSwipes([]);
      setContentSwipesTotal(item.swipesCount || parseInt(item.swipes, 10) || 0);
      setContentDealSwipesTotal(0);
    }
    fetchContentSwipes(item.id, item);
    fetchContentLikes(item.id, 1);
    fetchContentComments(item.id, 1);
  };

  // Fetch comments for Comments Moderation tab with filters & search
  const fetchModerationComments = async (page: number = 1) => {
    setModCommentsLoading(true);
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const res = await axios.get(`${API_BASE}/admin/merchants/${merchantId}/comments`, {
        ...config,
        params: {
          type: commentFilterType,
          search: commentSearch.trim() || undefined,
          page,
          limit: 15
        }
      });
      setModComments(res.data.comments || []);
      setModCommentsTotal(res.data.totalComments || 0);
      setModCommentsPage(res.data.page || 1);
      setModCommentsTotalPages(res.data.totalPages || 1);
    } catch (err) {
      console.error('Fetch moderation comments error:', err);
    } finally {
      setModCommentsLoading(false);
    }
  };

  useEffect(() => {
    if (activeSubTab === 'comments') {
      fetchModerationComments(1);
    }
  }, [activeSubTab, commentFilterType]);

  // Handle single comment deletion across modal, moderation tab, and shop counts
  const handleDeleteComment = async (commentId: number, reelId?: number) => {
    if (!window.confirm('Are you sure you want to permanently delete this comment?')) return;
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const res = await axios.delete(`${API_BASE}/admin/comments/${commentId}`, config);
      const affectedReelId = reelId || res.data?.reel_id;
      const remainingCount = res.data?.remainingCount;

      setContentComments(prev => prev.filter(c => c.id !== commentId));
      if (remainingCount !== undefined) {
        setContentCommentsTotal(remainingCount);
      } else {
        setContentCommentsTotal(prev => Math.max(0, prev - 1));
      }

      setModComments(prev => prev.filter(c => c.id !== commentId));
      setModCommentsTotal(prev => Math.max(0, prev - 1));

      setData((prev: any) => {
        if (!prev) return prev;
        const updateList = (list: any[]) =>
          (list || []).map(item => {
            if (item.id === affectedReelId) {
              const newC = remainingCount !== undefined ? remainingCount : Math.max(0, (item.commentsCount || parseInt(item.comments, 10) || 1) - 1);
              return { ...item, commentsCount: newC, comments: newC.toString() };
            }
            return item;
          });

        return {
          ...prev,
          posts: updateList(prev.posts),
          reels: updateList(prev.reels),
          stats: {
            ...prev.stats,
            totalComments: Math.max(0, (prev.stats?.totalComments || 1) - 1)
          }
        };
      });

      if (onUpdated) onUpdated();
    } catch (err) {
      alert('Failed to delete comment');
    }
  };

  if (loading) {
    return (
      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', minHeight: '420px', backgroundColor: '#FFFFFF', borderRadius: '18px', border: '1px solid #E2E8F0' }}>
        <RefreshCw size={34} color="#F05123" className="animate-spin" />
        <p style={{ marginTop: '14px', color: '#64748B', fontWeight: 600, fontSize: '14px' }}>Loading merchant profile & content...</p>
      </div>
    );
  }

  if (error || !data) {
    return (
      <div style={{ padding: '48px', textAlign: 'center', backgroundColor: 'white', borderRadius: '18px', border: '1px solid #E2E8F0' }}>
        <AlertCircle size={48} color="#EF4444" style={{ margin: '0 auto 16px auto' }} />
        <h2 style={{ fontSize: '20px', color: '#0F172A', marginBottom: '8px', fontWeight: 800 }}>Merchant Not Found</h2>
        <p style={{ color: '#64748B', marginBottom: '24px', fontSize: '14px' }}>{error || 'Unable to retrieve merchant information.'}</p>
        <button
          onClick={onBack}
          className="btn-saas btn-saas-dark"
        >
          <ArrowLeft size={16} /> Back to Merchant Accounts
        </button>
      </div>
    );
  }

  const { merchant, posts, reels, followers, recentComments } = data;
  const parsedBio = parseBioMetadata(merchant?.bio || '');
  const DEFAULT_PLACEHOLDER = '/placeholder.png';
  let effectiveCover = merchant?.coverImage || merchant?.cover || parsedBio.coverImage;
  if (!effectiveCover && ((posts && posts.length > 0) || (reels && reels.length > 0))) {
    const allContent = [...(posts || []), ...(reels || [])];
    const withThumb = allContent.find((c: any) => c.imageUrl && c.imageUrl.startsWith('http'));
    if (withThumb) effectiveCover = withThumb.imageUrl;
  }
  if (!effectiveCover) effectiveCover = DEFAULT_PLACEHOLDER;
  const effectiveCategory = merchant?.category || parsedBio.category || 'Restaurant & Cafe';
  const effectiveWebsite = merchant?.website || parsedBio.website;
  const effectiveBio = parsedBio.bio || merchant?.bio || '';
  const effectiveEmail = merchant?.email || parsedBio.email || '';

  // Weekly opening hours ordered starting from Today
  const fullSchedule = parseOpeningHoursToSchedule(merchant.openingHours);
  const dayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  const todayName = dayNames[new Date().getDay()];
  const todayIndexInSchedule = fullSchedule.findIndex(
    (d) => d.day.toLowerCase() === todayName.toLowerCase()
  );
  const orderedSchedule =
    todayIndexInSchedule >= 0
      ? [
          ...fullSchedule.slice(todayIndexInSchedule),
          ...fullSchedule.slice(0, todayIndexInSchedule),
        ]
      : fullSchedule;

  const statusNormalized = (merchant.status || 'active').toLowerCase();

  const filteredReels = (reels || []).filter((item: any) => {
    const isAdminUnpub = item.adminPublished === false || item.status === 'unpublished_by_admin';
    const isShopUnpub = !isAdminUnpub && (item.shopPublished === false || item.status === 'unpublished_by_shop');
    const isRemoved = item.status === 'removed';
    const isUnpublished = isRemoved || isAdminUnpub || isShopUnpub;

    if (reelStatusFilter === 'published' && isUnpublished) return false;
    if (reelStatusFilter === 'unpublished' && !isUnpublished) return false;

    if (reelSearchQuery.trim()) {
      const q = reelSearchQuery.trim().toLowerCase();
      const cap = (item.caption || '').toLowerCase();
      if (!cap.includes(q) && !String(item.id).includes(q)) return false;
    }
    return true;
  });

  return (
    <div className="fade-in" style={{ paddingBottom: '48px' }} onClick={() => setOpenMenuCardId(null)}>
      {/* Account Suspended / Deactivated Alert Banner */}
      {(statusNormalized === 'suspended' || statusNormalized === 'deactivated') && (
        <div style={{
          marginBottom: '18px',
          padding: '14px 20px',
          borderRadius: '14px',
          backgroundColor: statusNormalized === 'suspended' ? '#FFFBEB' : '#FEF2F2',
          border: `1px solid ${statusNormalized === 'suspended' ? '#FDE68A' : '#FECACA'}`,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          gap: '16px',
          flexWrap: 'wrap'
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
            <div style={{
              width: '38px',
              height: '38px',
              borderRadius: '10px',
              backgroundColor: statusNormalized === 'suspended' ? '#FEF3C7' : '#FEE2E2',
              color: statusNormalized === 'suspended' ? '#D97706' : '#DC2626',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              flexShrink: 0
            }}>
              <AlertTriangle size={20} />
            </div>
            <div>
              <div style={{ fontSize: '14px', fontWeight: 700, color: statusNormalized === 'suspended' ? '#92400E' : '#991B1B' }}>
                Shop Account is {statusNormalized === 'suspended' ? 'Suspended' : 'Deactivated'}
              </div>
              <div style={{ fontSize: '12.5px', color: '#475569' }}>
                <strong>Reason:</strong> {merchant.statusReason || 'No specific reason provided by Admin.'}
              </div>
            </div>
          </div>
          <button
            onClick={handleReactivateAccount}
            disabled={isUpdatingStatus}
            className="btn-saas"
            style={{ backgroundColor: '#16A34A', color: '#FFFFFF' }}
          >
            <CheckCircle size={14} /> Reactivate Account
          </button>
        </div>
      )}

      {/* =========================================================
          2-COLUMN SPLIT LAYOUT (LEFT: HEADER + TABS + CONTENT | RIGHT: SHOP DETAILS)
          ========================================================= */}
      <div className="merchant-split-layout">
        {/* ==================== LEFT COLUMN ==================== */}
        <div style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: '18px', height: '100%' }}>
          {/* 1. TOP HEADER & 5-TAB NAVIGATION CARD */}
          <div className="saas-card" style={{ borderRadius: '16px', overflow: 'hidden', padding: 0 }}>
            {/* Upper Row: Shop Identity + Status Dropdown + Edit/Delete Actions */}
            <div style={{
              padding: '20px 22px 16px 22px',
              display: 'flex',
              alignItems: 'flex-start',
              justifyContent: 'space-between',
              gap: '16px',
              flexWrap: 'wrap'
            }}>
              {/* Left: Back Arrow + Circular Shop Logo + Name/Status/Category/Pills */}
              <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                <button
                  onClick={onBack}
                  style={{
                    width: '36px',
                    height: '36px',
                    borderRadius: '50%',
                    border: '1px solid #E2E8F0',
                    backgroundColor: '#FFFFFF',
                    color: '#334155',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    boxShadow: '0 1px 2px rgba(15, 23, 42, 0.04)',
                    flexShrink: 0
                  }}
                  title="Back to Merchant Accounts"
                >
                  <ArrowLeft size={16} />
                </button>

                <div style={{
                  width: '62px',
                  height: '62px',
                  borderRadius: '50%',
                  backgroundColor: '#0F4C81',
                  border: '2px solid #FFFFFF',
                  boxShadow: '0 2px 10px rgba(15, 23, 42, 0.12)',
                  overflow: 'hidden',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  flexShrink: 0
                }}>
                  <img
                    src={merchant.userPhoto || DEFAULT_PLACEHOLDER}
                    alt={merchant.username}
                    onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                    style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                  />
                </div>

                <div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
                    <h1 style={{ fontSize: '21px', fontWeight: 800, color: '#0F172A', margin: 0, letterSpacing: '-0.02em', display: 'flex', alignItems: 'center', gap: '6px' }}>
                      {merchant.username || 'Shop Profile'}
                      {merchant.isVerified && (
                        <span title="Verified Merchant" style={{ display: 'inline-flex' }}>
                          <ShieldCheck size={18} color="#2563EB" />
                        </span>
                      )}
                    </h1>
                    <span className={`status-pill ${statusNormalized}`}>
                      {statusNormalized === 'suspended' ? 'Suspended' : statusNormalized === 'deactivated' ? 'Deactivated' : 'Active'}
                    </span>
                  </div>

                  <div style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '12.5px', color: '#64748B', marginTop: '4px', fontWeight: 500, flexWrap: 'wrap' }}>
                    <span>🍴 {effectiveCategory}</span>
                    <span style={{ color: '#CBD5E1' }}>•</span>
                    <span>⚡ {effectiveBio ? (effectiveBio.length > 42 ? `${effectiveBio.slice(0, 42)}...` : effectiveBio) : 'Fast food'}</span>
                  </div>

                  <div style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '11.5px', color: '#64748B', marginTop: '8px', flexWrap: 'wrap' }}>
                    <span style={{
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '5px',
                      backgroundColor: '#ECFDF5',
                      color: '#047857',
                      border: '1px solid #A7F3D0',
                      padding: '2px 9px',
                      borderRadius: '6px',
                      fontWeight: 700
                    }}>
                      <span style={{ width: '6px', height: '6px', borderRadius: '50%', backgroundColor: '#10B981' }} />
                      Shop ID: #{merchant.shopId || merchant.id}
                    </span>

                    <span style={{
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '5px',
                      backgroundColor: '#EFF6FF',
                      color: '#1D4ED8',
                      border: '1px solid #BFDBFE',
                      padding: '2px 9px',
                      borderRadius: '6px',
                      fontWeight: 700
                    }}>
                      <Store size={11} color="#2563EB" />
                      Account ID: #{merchant.id.toString().padStart(4, '0')}
                    </span>

                    <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px', padding: '2px 6px' }}>
                      <Calendar size={12} color="#64748B" /> Joined: <strong style={{ color: '#0F172A' }}>{new Date(merchant.created_at || Date.now()).toLocaleDateString('en-GB')}</strong>
                    </span>

                    <button
                      type="button"
                      onClick={async () => {
                        try {
                          const res = await axios.put(`${API_BASE}/admin/merchants/${merchant.id}/toggle-rewards`, {}, { headers: { Authorization: `Bearer ${token}` } });
                          setData((prev: any) => ({ ...prev, merchant: { ...prev.merchant, isRewardEnabled: res.data.isRewardEnabled } }));
                        } catch (_) {}
                      }}
                      style={{
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: '7px',
                        backgroundColor: merchant.isRewardEnabled !== false ? '#F0FDF4' : '#F8FAFC',
                        border: `1px solid ${merchant.isRewardEnabled !== false ? '#BBF7D0' : '#E2E8F0'}`,
                        padding: '3px 6px 3px 9px',
                        borderRadius: '999px',
                        fontWeight: 700,
                        fontSize: '11.5px',
                        cursor: 'pointer'
                      }}
                      title="Click to toggle MyDD Rewards for this shop"
                    >
                      <span style={{ color: '#475569', fontWeight: 600 }}>Reward:</span>
                      {/* Toggle Switch Track */}
                      <span
                        style={{
                          width: '32px',
                          height: '18px',
                          borderRadius: '999px',
                          backgroundColor: merchant.isRewardEnabled !== false ? '#16A34A' : '#CBD5E1',
                          position: 'relative',
                          display: 'inline-flex',
                          alignItems: 'center',
                          padding: '2px',
                          transition: 'background-color 0.2s ease',
                          flexShrink: 0
                        }}
                      >
                        {/* Toggle Switch Knob */}
                        <span
                          style={{
                            width: '14px',
                            height: '14px',
                            borderRadius: '50%',
                            backgroundColor: '#FFFFFF',
                            boxShadow: '0 1px 3px rgba(0, 0, 0, 0.25)',
                            transform: merchant.isRewardEnabled !== false ? 'translateX(14px)' : 'translateX(0px)',
                            transition: 'transform 0.2s cubic-bezier(0.16, 1, 0.3, 1)'
                          }}
                        />
                      </span>
                    </button>
                  </div>
                </div>
              </div>

              {/* Right: Status Dropdown Pill + Blue Edit Shop + Red Delete Shop + More */}
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap' }}>
                {/* Status Dropdown Pill (from screenshot 1) */}
                <div style={{
                  position: 'relative',
                  display: 'inline-flex',
                  alignItems: 'center',
                  backgroundColor: '#FFFFFF',
                  border: '1px solid #E2E8F0',
                  borderRadius: '999px',
                  padding: '0 12px',
                  height: '36px',
                  boxShadow: '0 1px 2px rgba(15, 23, 42, 0.04)'
                }}>
                  <span style={{
                    width: '8px',
                    height: '8px',
                    borderRadius: '50%',
                    backgroundColor: statusNormalized === 'active' ? '#16A34A' : statusNormalized === 'suspended' ? '#D97706' : '#DC2626',
                    marginRight: '8px',
                    flexShrink: 0
                  }} />
                  <span style={{ fontSize: '12.5px', color: '#64748B', fontWeight: 500, marginRight: '4px' }}>Status:</span>
                  <select
                    value={merchant.status || 'active'}
                    onChange={(e) => handleStatusChange(e.target.value)}
                    style={{
                      border: 'none',
                      background: 'transparent',
                      fontSize: '12.5px',
                      fontWeight: 700,
                      color: '#0F172A',
                      cursor: 'pointer',
                      paddingRight: '4px',
                      outline: 'none',
                      boxShadow: 'none'
                    }}
                  >
                    <option value="active">Active</option>
                    <option value="suspended">Suspended</option>
                    <option value="deactivated">Deactivated</option>
                  </select>
                </div>

                {/* Blue Edit Shop Button */}
                <button
                  onClick={openEditProfileModal}
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: '6px',
                    height: '36px',
                    padding: '0 16px',
                    borderRadius: '10px',
                    backgroundColor: '#3B82F6',
                    color: '#FFFFFF',
                    border: 'none',
                    fontSize: '12.5px',
                    fontWeight: 700,
                    boxShadow: '0 2px 6px rgba(59, 130, 246, 0.28)'
                  }}
                >
                  <Pencil size={13} /> Edit Shop
                </button>

                {/* Soft Red Delete Shop Button */}
                <button
                  onClick={() => setShowDeleteShopModal(true)}
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: '6px',
                    height: '36px',
                    padding: '0 15px',
                    borderRadius: '10px',
                    backgroundColor: '#FFF1F2',
                    color: '#E11D48',
                    border: '1px solid #FECDD3',
                    fontSize: '12.5px',
                    fontWeight: 700
                  }}
                >
                  <Trash2 size={13} /> Delete Shop
                </button>

                {/* 3-Dots Button */}
                <button
                  type="button"
                  onClick={() => setActiveSubTab('settings')}
                  title="Shop Info & Settings"
                  style={{
                    width: '36px',
                    height: '36px',
                    borderRadius: '10px',
                    border: '1px solid #E2E8F0',
                    backgroundColor: '#FFFFFF',
                    color: '#64748B',
                    display: 'inline-flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    padding: 0
                  }}
                >
                  <MoreHorizontal size={16} />
                </button>
              </div>
            </div>

            {/* Bottom Row of Top Card: The 5 Menu Tabs (from screenshot 3) */}
            <div style={{
              display: 'flex',
              alignItems: 'center',
              borderTop: '1px solid #F1F5F9',
              padding: '0 16px',
              gap: '4px',
              overflowX: 'auto',
              backgroundColor: '#FFFFFF'
            }}>
              {[
                { id: 'reels', label: `Reels (${reels?.length || 0})`, icon: Video },
                { id: 'posts', label: `Posts (${posts?.length || 0})`, icon: ImageIcon },
                { id: 'followers', label: `Followers (${followers?.length || 0})`, icon: Users },
                { id: 'comments', label: `Comments Moderation (${modCommentsTotal || recentComments?.length || 0})`, icon: MessageSquare },
                { id: 'settings', label: 'Shop Info & Settings', icon: Store }
              ].map((tab) => {
                const IconComponent = tab.icon;
                const isActive = activeSubTab === tab.id;
                return (
                  <button
                    key={tab.id}
                    onClick={() => setActiveSubTab(tab.id as any)}
                    style={{
                      padding: '13px 16px',
                      backgroundColor: 'transparent',
                      border: 'none',
                      borderBottom: isActive ? '2.5px solid #2563EB' : '2.5px solid transparent',
                      color: isActive ? '#2563EB' : '#64748B',
                      fontWeight: isActive ? 700 : 600,
                      fontSize: '13px',
                      cursor: 'pointer',
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '7px',
                      whiteSpace: 'nowrap',
                      transition: 'all 0.15s ease'
                    }}
                  >
                    <IconComponent size={15} />
                    {tab.label}
                  </button>
                );
              })}
            </div>
          </div>

          {/* =========================================================
              TAB 1: SHOP REELS GRID CARD
              ========================================================= */}
          {activeSubTab === 'reels' && (
            <div className="saas-card" style={{ padding: '20px 22px', borderRadius: '16px', flex: 1 }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '18px', gap: '14px', flexWrap: 'wrap' }}>
                <div>
                  <h3 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 2px 0' }}>
                    Shop Reels ({filteredReels.length})
                  </h3>
                  <p style={{ fontSize: '12.5px', color: '#64748B', margin: 0 }}>
                    Manage and moderate your shop's latest reels
                  </p>
                </div>

                <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
                  {/* Search Reels Input */}
                  <div style={{ position: 'relative', display: 'flex', alignItems: 'center' }}>
                    <Search size={14} color="#94A3B8" style={{ position: 'absolute', left: '11px', pointerEvents: 'none' }} />
                    <input
                      type="text"
                      placeholder="Search reels..."
                      value={reelSearchQuery}
                      onChange={(e) => setReelSearchQuery(e.target.value)}
                      style={{
                        height: '36px',
                        width: '200px',
                        padding: '0 12px 0 32px',
                        borderRadius: '9px',
                        border: '1px solid #E2E8F0',
                        backgroundColor: '#F8FAFC',
                        fontSize: '12.5px',
                        color: '#0F172A'
                      }}
                    />
                  </div>

                  {/* Status Filter Dropdown */}
                  <select
                    value={reelStatusFilter}
                    onChange={(e) => setReelStatusFilter(e.target.value as any)}
                    style={{
                      height: '36px',
                      padding: '0 12px',
                      borderRadius: '9px',
                      border: '1px solid #E2E8F0',
                      backgroundColor: '#FFFFFF',
                      fontSize: '12.5px',
                      fontWeight: 600,
                      color: '#334155',
                      cursor: 'pointer'
                    }}
                  >
                    <option value="all">All Status</option>
                    <option value="published">Published</option>
                    <option value="unpublished">Unpublished</option>
                  </select>

                  <button
                    onClick={() => {
                      setContentType('REEL');
                      setShowAddContentModal(true);
                    }}
                    className="btn-saas btn-saas-primary btn-saas-rect"
                    style={{ height: '36px', padding: '0 14px', fontSize: '12.5px' }}
                  >
                    <Upload size={13} /> Upload Reel
                  </button>
                </div>
              </div>

              {filteredReels.length === 0 ? (
                <div style={{ padding: '48px 24px', textAlign: 'center', color: '#64748B', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px dashed #CBD5E1' }}>
                  <Video size={40} color="#CBD5E1" style={{ margin: '0 auto 10px auto' }} />
                  <p style={{ fontWeight: 700, fontSize: '15px', margin: '0 0 6px 0', color: '#1E293B' }}>No reels found</p>
                  <p style={{ fontSize: '13px', margin: '0 0 16px 0' }}>
                    {reels?.length === 0
                      ? 'Click the "Upload Reel" button above to publish this shop\'s first short video.'
                      : 'Try clearing your search or status filter.'}
                  </p>
                </div>
              ) : (
                <div className="shop-reels-grid">
                  {filteredReels.map((item: any) => {
                    const isAdminUnpub = item.adminPublished === false || item.status === 'unpublished_by_admin';
                    const isShopUnpub = !isAdminUnpub && (item.shopPublished === false || item.status === 'unpublished_by_shop');
                    const isRemoved = item.status === 'removed';
                    const isUnpublished = isRemoved || isAdminUnpub || isShopUnpub;
                    const likeCount = item.likesCount !== undefined ? item.likesCount : (parseInt(item.likes, 10) || 0);
                    const commentCount = item.commentsCount !== undefined ? item.commentsCount : (parseInt(item.comments, 10) || 0);
                    const swipesCount = Number(item.swipesCount || 0);
                    const viewsCount = Number(item.viewsCount !== undefined ? item.viewsCount : (item.views !== undefined ? item.views : Math.max(likeCount * 4 + commentCount * 3, 0))) || 0;

                    const viewsShort = viewsCount >= 1000000
                      ? `${(viewsCount / 1000000).toFixed(1).replace(/\.0$/, '')}M`
                      : viewsCount >= 1000
                      ? `${(viewsCount / 1000).toFixed(1).replace(/\.0$/, '')}K`
                      : `${viewsCount}`;

                    const createdDate = new Date(item.created_at || Date.now());
                    const diffMs = Math.max(0, Date.now() - createdDate.getTime());
                    const diffMins = Math.floor(diffMs / 60000);
                    const diffHours = Math.floor(diffMins / 60);
                    const diffDays = Math.floor(diffHours / 24);
                    const timeAgoFormatted = diffMins < 1
                      ? 'Just now'
                      : diffMins < 60
                      ? `${diffMins}m ago`
                      : diffHours < 24
                      ? `${diffHours} ${diffHours === 1 ? 'hr' : 'hrs'} ago`
                      : `${diffDays} ${diffDays === 1 ? 'day' : 'days'} ago`;

                    let rawCaption = item.caption || '';
                    let extractedDealTitle = '';
                    for (const marker of ['||DEAL_DATA:', '||MENU_DATA:']) {
                      const mIdx = rawCaption.indexOf(marker);
                      if (mIdx >= 0) {
                        const jsonPart = rawCaption.substring(mIdx + marker.length).trim();
                        try {
                          const parsed = JSON.parse(jsonPart.split('\n')[0]);
                          if (parsed?.title && !extractedDealTitle) extractedDealTitle = parsed.title;
                        } catch (_) {}
                        rawCaption = rawCaption.substring(0, mIdx).trim();
                      }
                    }
                    const captionLines = rawCaption.split('\n').map((s: string) => s.trim()).filter(Boolean);
                    const primaryTitle = captionLines[0] || extractedDealTitle || 'Untitled Shop Reel';

                    return (
                      <div
                        key={item.id}
                        className="saas-card saas-card-hover"
                        style={{
                          display: 'flex',
                          flexDirection: 'column',
                          position: 'relative',
                          borderRadius: '14px',
                          border: '1px solid #E2E8F0',
                          boxShadow: '0 1px 3px rgba(15, 23, 42, 0.03)'
                        }}
                      >
                        {/* Thumbnail Header */}
                        <div
                          onClick={() => openContentDetails(item)}
                          style={{
                            height: '155px',
                            backgroundColor: '#0F172A',
                            position: 'relative',
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            cursor: 'pointer',
                            overflow: 'hidden',
                            borderRadius: '13px 13px 0 0'
                          }}
                        >
                          {item.imageUrl ? (
                            <img
                              src={item.imageUrl}
                              alt={primaryTitle}
                              onError={(e: any) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                              style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                            />
                          ) : item.videoUrl ? (
                            <video
                              src={item.videoUrl}
                              muted
                              playsInline
                              preload="metadata"
                              style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                            />
                          ) : (
                            <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '6px', color: '#64748B' }}>
                              <Video size={32} />
                              <span style={{ fontSize: '11px', fontWeight: 600 }}>Reel Video</span>
                            </div>
                          )}

                          {/* Top-Left Status Pill */}
                          <span style={{
                            position: 'absolute',
                            top: '10px',
                            left: '10px',
                            padding: '4px 10px',
                            borderRadius: '999px',
                            fontSize: '11px',
                            fontWeight: 700,
                            backgroundColor: isUnpublished ? '#EF4444' : '#16A34A',
                            color: '#FFFFFF',
                            display: 'inline-flex',
                            alignItems: 'center',
                            gap: '5px',
                            boxShadow: '0 2px 6px rgba(0,0,0,0.22)'
                          }}>
                            <span style={{
                              width: '6px',
                              height: '6px',
                              borderRadius: '50%',
                              backgroundColor: '#FFFFFF',
                              display: 'inline-block'
                            }} />
                            {isRemoved ? 'Removed' : isUnpublished ? 'Unpublished' : 'Published'}
                          </span>

                          {/* Bottom-Right Duration Badge */}
                          <span style={{
                            position: 'absolute',
                            bottom: '10px',
                            right: '10px',
                            padding: '3.5px 8px',
                            borderRadius: '6px',
                            fontSize: '11px',
                            fontWeight: 700,
                            backgroundColor: 'rgba(15, 23, 42, 0.84)',
                            color: '#FFFFFF',
                            display: 'inline-flex',
                            alignItems: 'center',
                            gap: '4px',
                            backdropFilter: 'blur(4px)'
                          }}>
                            <Play size={9} fill="#FFFFFF" color="#FFFFFF" />
                            {item.duration || '00:30'}
                          </span>
                        </div>

                        {/* Card Body (matching screenshot 2) */}
                        <div style={{ padding: '12px 14px', display: 'flex', flexDirection: 'column', gap: '8px' }}>
                          {/* Row 1: Title + 3-Dots Menu */}
                          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '6px' }}>
                            <div
                              onClick={() => openContentDetails(item)}
                              style={{
                                fontSize: '14px',
                                fontWeight: 700,
                                color: '#0F172A',
                                whiteSpace: 'nowrap',
                                overflow: 'hidden',
                                textOverflow: 'ellipsis',
                                cursor: 'pointer',
                                flex: 1
                              }}
                              title={primaryTitle}
                            >
                              {primaryTitle}
                            </div>

                            <div style={{ position: 'relative', flexShrink: 0 }} onClick={(e) => e.stopPropagation()}>
                              <button
                                type="button"
                                onClick={() => setOpenMenuCardId(openMenuCardId === item.id ? null : item.id)}
                                style={{
                                  width: '26px',
                                  height: '26px',
                                                                  borderRadius: '8px',
                                  border: 'none',
                                  backgroundColor: openMenuCardId === item.id ? '#F1F5F9' : 'transparent',
                                  color: '#64748B',
                                  display: 'flex',
                                  alignItems: 'center',
                                  justifyContent: 'center',
                                  padding: 0
                                }}
                                title="Reel Actions"
                              >
                                <MoreVertical size={15} />
                              </button>

                              {openMenuCardId === item.id && (
                                <div style={{
                                  position: 'absolute',
                                  bottom: '30px',
                                  right: 0,
                                  width: '175px',
                                  backgroundColor: '#FFFFFF',
                                  borderRadius: '12px',
                                  border: '1px solid #E2E8F0',
                                  boxShadow: '0 10px 25px rgba(15, 23, 42, 0.16)',
                                  padding: '6px',
                                  zIndex: 50
                                }}>
                                  <button
                                    onClick={() => { setOpenMenuCardId(null); openContentDetails(item); }}
                                    style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                                  >
                                    <Eye size={14} color="#2563EB" /> View Details
                                  </button>
                                  <button
                                    onClick={() => { setOpenMenuCardId(null); handleTogglePublish(item); }}
                                    style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: isAdminUnpub ? '#16A34A' : '#D97706', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                                  >
                                    {isAdminUnpub ? <Eye size={14} /> : <EyeOff size={14} />}
                                    {isAdminUnpub ? 'Publish Reel' : 'Unpublish Reel'}
                                  </button>
                                  <button
                                    onClick={() => {
                                      setOpenMenuCardId(null);
                                      setEditingContent({ ...item });
                                      setShowEditContentModal(true);
                                    }}
                                    style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#334155', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                                  >
                                    <Pencil size={14} /> Edit Reel
                                  </button>
                                  <button
                                    onClick={() => { setOpenMenuCardId(null); handleDeleteContent(item.id); }}
                                    style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#E11D48', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                                  >
                                    <Trash2 size={14} /> Delete Reel
                                  </button>
                                </div>
                              )}
                            </div>
                          </div>

                          {/* Row 2: Views, Likes, Comments */}
                          <div
                            onClick={() => openContentDetails(item)}
                            style={{
                              display: 'flex',
                              alignItems: 'center',
                              gap: '14px',
                              fontSize: '12px',
                              fontWeight: 600,
                              color: '#64748B',
                              cursor: 'pointer'
                            }}
                          >
                            <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                              <Eye size={13} color="#64748B" /> {viewsShort}
                            </span>
                            <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                              <Heart size={13} color="#64748B" /> {likeCount}
                            </span>
                            <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                              <MessageSquare size={13} color="#64748B" /> {commentCount}
                            </span>
                            {swipesCount > 0 && (
                              <span style={{ display: 'inline-flex', alignItems: 'center', gap: '3px', color: '#4F46E5' }} title="Swiped Users">
                                👆 {swipesCount}
                              </span>
                            )}
                          </div>

                          {/* Row 3: Time Ago */}
                          <div
                            onClick={() => openContentDetails(item)}
                            style={{
                              display: 'flex',
                              alignItems: 'center',
                              gap: '5px',
                              fontSize: '11.5px',
                              color: '#94A3B8',
                              fontWeight: 500,
                              cursor: 'pointer'
                            }}
                          >
                            <Clock size={12} color="#94A3B8" />
                            <span>{timeAgoFormatted}</span>
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>
          )}

      {/* =========================================================
          TAB 2: SHOP POSTS GRID
          ========================================================= */}
      {activeSubTab === 'posts' && (
        <div className="saas-card" style={{ padding: '20px 22px', borderRadius: '16px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '18px', gap: '16px', flexWrap: 'wrap' }}>
            <div>
              <h3 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 2px 0' }}>
                Shop Posts ({posts?.length || 0})
              </h3>
              <p style={{ fontSize: '12.5px', color: '#64748B', margin: 0 }}>
                Manage and moderate photo posts and promotional announcements
              </p>
            </div>
            <button
              onClick={() => {
                setContentType('POST');
                setShowAddContentModal(true);
              }}
              className="btn-saas btn-saas-primary btn-saas-rect"
              style={{ padding: '9px 18px' }}
            >
              <Plus size={14} /> Upload Post
            </button>
          </div>

          {posts?.length === 0 ? (
            <div className="saas-card" style={{ padding: '56px 24px', textAlign: 'center', color: '#64748B' }}>
              <ImageIcon size={42} color="#CBD5E1" style={{ margin: '0 auto 12px auto' }} />
              <p style={{ fontWeight: 700, fontSize: '15px', margin: '0 0 6px 0', color: '#1E293B' }}>No photo posts yet</p>
              <p style={{ fontSize: '13px', margin: '0 0 18px 0' }}>Publish images, deals, or announcements for this shop.</p>
              <button
                onClick={() => {
                  setContentType('POST');
                  setShowAddContentModal(true);
                }}
                className="btn-saas btn-saas-primary"
              >
                <Plus size={15} /> Create First Post
              </button>
            </div>
          ) : (
            <div className="shop-reels-grid">
              {posts.map((item: any) => {
                const isAdminUnpub = item.adminPublished === false || item.status === 'unpublished_by_admin';
                const isShopUnpub = !isAdminUnpub && (item.shopPublished === false || item.status === 'unpublished_by_shop');
                const isRemoved = item.status === 'removed';
                const isUnpublished = isRemoved || isAdminUnpub || isShopUnpub;
                const likeCount = item.likesCount !== undefined ? item.likesCount : (parseInt(item.likes, 10) || 0);
                const commentCount = item.commentsCount !== undefined ? item.commentsCount : (parseInt(item.comments, 10) || 0);
                const viewsCount = Number(item.viewsCount !== undefined ? item.viewsCount : Math.max(likeCount * 3 + commentCount * 2, 0)) || 0;

                const viewsFormatted = viewsCount >= 1000000
                  ? `${(viewsCount / 1000000).toFixed(1).replace(/\.0$/, '')}M views`
                  : viewsCount >= 1000
                  ? `${(viewsCount / 1000).toFixed(1).replace(/\.0$/, '')}K views`
                  : `${viewsCount} views`;

                const createdDate = new Date(item.created_at || Date.now());
                const diffMs = Math.max(0, Date.now() - createdDate.getTime());
                const diffMins = Math.floor(diffMs / 60000);
                const diffHours = Math.floor(diffMins / 60);
                const diffDays = Math.floor(diffHours / 24);
                const timeAgoFormatted = diffMins < 1
                  ? 'Just now'
                  : diffMins < 60
                  ? `${diffMins}m ago`
                  : diffHours < 24
                  ? `${diffHours} ${diffHours === 1 ? 'hr' : 'hrs'} ago`
                  : `${diffDays} ${diffDays === 1 ? 'day' : 'days'} ago`;

                let rawCaption = item.caption || '';
                let extractedDealTitle = '';
                for (const marker of ['||DEAL_DATA:', '||MENU_DATA:']) {
                  const mIdx = rawCaption.indexOf(marker);
                  if (mIdx >= 0) {
                    const jsonPart = rawCaption.substring(mIdx + marker.length).trim();
                    try {
                      const parsed = JSON.parse(jsonPart.split('\n')[0]);
                      if (parsed?.title && !extractedDealTitle) extractedDealTitle = parsed.title;
                    } catch (_) {}
                    rawCaption = rawCaption.substring(0, mIdx).trim();
                  }
                }
                const captionLines = rawCaption.split('\n').map((s: string) => s.trim()).filter(Boolean);
                const primaryTitle = captionLines[0] || extractedDealTitle || 'Untitled Shop Post';

                return (
                  <div
                    key={item.id}
                    className="saas-card saas-card-hover"
                    style={{
                      display: 'flex',
                      flexDirection: 'column',
                      position: 'relative',
                      borderRadius: '14px'
                    }}
                  >
                    <div
                      onClick={() => openContentDetails(item)}
                      style={{
                        height: '205px',
                        backgroundColor: '#F1F5F9',
                        position: 'relative',
                        cursor: 'pointer',
                        overflow: 'hidden',
                        borderRadius: '13px 13px 0 0'
                      }}
                    >
                      <img
                        src={item.imageUrl || item.videoUrl || DEFAULT_PLACEHOLDER}
                        alt={primaryTitle}
                        style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                        onError={(e: any) => { e.target.src = DEFAULT_PLACEHOLDER; }}
                      />

                      <span style={{
                        position: 'absolute',
                        top: '10px',
                        left: '10px',
                        padding: '4px 10px',
                        borderRadius: '999px',
                        fontSize: '11px',
                        fontWeight: 700,
                        backgroundColor: isUnpublished ? '#EF4444' : '#16A34A',
                        color: '#FFFFFF',
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: '5px',
                        boxShadow: '0 2px 6px rgba(0,0,0,0.22)'
                      }}>
                        <span style={{
                          width: '6px',
                          height: '6px',
                          borderRadius: '50%',
                          backgroundColor: '#FFFFFF',
                          display: 'inline-block'
                        }} />
                        {isRemoved ? 'Removed' : isUnpublished ? 'Unpublished' : 'Published'}
                      </span>
                    </div>

                    <div style={{
                      padding: '12px 12px',
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: '6px',
                      position: 'relative'
                    }}>
                      <div
                        style={{ minWidth: 0, flex: 1, cursor: 'pointer' }}
                        onClick={() => openContentDetails(item)}
                      >
                        <div
                          style={{
                            fontSize: '13.5px',
                            fontWeight: 700,
                            color: '#0F172A',
                            whiteSpace: 'nowrap',
                            overflow: 'hidden',
                            textOverflow: 'ellipsis'
                          }}
                          title={primaryTitle}
                        >
                          {primaryTitle}
                        </div>
                        <div style={{
                          display: 'flex',
                          alignItems: 'center',
                          gap: '5px',
                          fontSize: '11.5px',
                          fontWeight: 500,
                          color: '#64748B',
                          marginTop: '4px',
                          whiteSpace: 'nowrap',
                          overflow: 'hidden',
                          textOverflow: 'ellipsis'
                        }}>
                          <Eye size={13} color="#64748B" style={{ flexShrink: 0 }} />
                          <span>{viewsFormatted}</span>
                          <span>•</span>
                          <span>{timeAgoFormatted}</span>
                        </div>
                      </div>

                      <div style={{ position: 'relative', flexShrink: 0 }} onClick={(e) => e.stopPropagation()}>
                        <button
                          type="button"
                          onClick={() => setOpenMenuCardId(openMenuCardId === item.id ? null : item.id)}
                          style={{
                            width: '26px',
                            height: '26px',
                            borderRadius: '8px',
                            border: 'none',
                            backgroundColor: openMenuCardId === item.id ? '#F1F5F9' : 'transparent',
                            color: '#64748B',
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            padding: 0
                          }}
                          title="Post Actions"
                        >
                          <MoreVertical size={15} />
                        </button>

                        {openMenuCardId === item.id && (
                          <div style={{
                            position: 'absolute',
                            bottom: '30px',
                            right: 0,
                            width: '175px',
                            backgroundColor: '#FFFFFF',
                            borderRadius: '12px',
                            border: '1px solid #E2E8F0',
                            boxShadow: '0 10px 25px rgba(15, 23, 42, 0.16)',
                            padding: '6px',
                            zIndex: 50
                          }}>
                            <button
                              onClick={() => { setOpenMenuCardId(null); openContentDetails(item); }}
                              style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                            >
                              <Eye size={14} color="#2563EB" /> View Details
                            </button>
                            <button
                              onClick={() => { setOpenMenuCardId(null); handleTogglePublish(item); }}
                              style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: isAdminUnpub ? '#16A34A' : '#D97706', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                            >
                              {isAdminUnpub ? <Eye size={14} /> : <EyeOff size={14} />}
                              {isAdminUnpub ? 'Publish Post' : 'Unpublish Post'}
                            </button>
                            <button
                              onClick={() => {
                                setOpenMenuCardId(null);
                                setEditingContent({ ...item });
                                setShowEditContentModal(true);
                              }}
                              style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#334155', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                            >
                              <Pencil size={14} /> Edit Post
                            </button>
                            <button
                              onClick={() => { setOpenMenuCardId(null); handleDeleteContent(item.id); }}
                              style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#E11D48', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                            >
                              <Trash2 size={14} /> Delete Post
                            </button>
                          </div>
                        )}
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}

      {/* =========================================================
          TAB 3: FOLLOWERS
          ========================================================= */}
      {activeSubTab === 'followers' && (
        <div className="saas-card" style={{ padding: '24px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '18px' }}>
            <div>
              <h3 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 2px 0' }}>
                Shop Followers ({followers?.length || 0})
              </h3>
              <p style={{ fontSize: '12.5px', color: '#64748B', margin: 0 }}>
                Mobile app users currently following {merchant.username}
              </p>
            </div>
          </div>

          {followers?.length === 0 ? (
            <div style={{ textAlign: 'center', padding: '48px 0', color: '#64748B', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px dashed #CBD5E1' }}>
              <Users size={38} color="#CBD5E1" style={{ margin: '0 auto 10px auto' }} />
              <p style={{ fontWeight: 600, color: '#334155', margin: '0 0 4px 0' }}>No followers yet</p>
              <p style={{ fontSize: '13px', margin: 0 }}>When users follow this shop in the mobile app, they will appear here.</p>
            </div>
          ) : (
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(260px, 1fr))', gap: '14px' }}>
              {followers.map((f: any) => (
                <div key={f.id} style={{ display: 'flex', alignItems: 'center', gap: '12px', padding: '14px', border: '1px solid #E2E8F0', borderRadius: '12px', backgroundColor: '#F8FAFC' }}>
                  <div style={{ width: '42px', height: '42px', borderRadius: '50%', backgroundColor: '#FFFFFF', border: '1px solid #E2E8F0', overflow: 'hidden', flexShrink: 0 }}>
                    <img 
                      src={f.userPhoto || DEFAULT_PLACEHOLDER} 
                      alt={f.username} 
                      onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                      style={{ width: '100%', height: '100%', objectFit: 'cover' }} 
                    />
                  </div>
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, fontSize: '14px', color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {f.username || 'App User'}
                    </div>
                    <div style={{ fontSize: '12px', color: '#64748B', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {f.email || 'Mobile App Follower'}
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* =========================================================
          TAB 4: COMMENTS MODERATION
          ========================================================= */}
      {activeSubTab === 'comments' && (
        <div className="saas-card" style={{ padding: '24px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', flexWrap: 'wrap', gap: '12px' }}>
            <div>
              <h3 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0' }}>
                Comments Moderation
              </h3>
              <p style={{ fontSize: '12.5px', color: '#64748B', margin: 0 }}>
                Review and moderate user comments across all reels and posts ({modCommentsTotal} total)
              </p>
            </div>

            <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
              <div style={{ display: 'flex', backgroundColor: '#F1F5F9', padding: '3px', borderRadius: '10px' }}>
                {(['ALL', 'POST', 'REEL'] as const).map((t) => (
                  <button
                    key={t}
                    onClick={() => setCommentFilterType(t)}
                    style={{
                      padding: '6px 14px',
                      borderRadius: '8px',
                      border: 'none',
                      fontSize: '12px',
                      fontWeight: 700,
                      cursor: 'pointer',
                      backgroundColor: commentFilterType === t ? 'white' : 'transparent',
                      color: commentFilterType === t ? '#F05123' : '#64748B',
                      boxShadow: commentFilterType === t ? '0 1px 3px rgba(0,0,0,0.08)' : 'none'
                    }}
                  >
                    {t === 'ALL' ? 'All Content' : t === 'POST' ? 'Posts Only' : 'Reels Only'}
                  </button>
                ))}
              </div>

              <form 
                onSubmit={(e) => {
                  e.preventDefault();
                  fetchModerationComments(1);
                }}
                style={{ display: 'flex', alignItems: 'center', gap: '6px' }}
              >
                <div style={{ position: 'relative', display: 'flex', alignItems: 'center' }}>
                  <Search size={14} color="#94A3B8" style={{ position: 'absolute', left: '10px' }} />
                  <input
                    type="text"
                    placeholder="Search user or comment..."
                    value={commentSearch}
                    onChange={(e) => setCommentSearch(e.target.value)}
                    style={{
                      padding: '7px 28px 7px 32px',
                      borderRadius: '8px',
                      border: '1px solid #CBD5E1',
                      fontSize: '13px',
                      width: '210px'
                    }}
                  />
                  {commentSearch && (
                    <button
                      type="button"
                      onClick={() => {
                        setCommentSearch('');
                        setTimeout(() => fetchModerationComments(1), 0);
                      }}
                      style={{
                        position: 'absolute',
                        right: '8px',
                        background: 'none',
                        border: 'none',
                        color: '#94A3B8',
                        padding: 0
                      }}
                    >
                      <X size={14} />
                    </button>
                  )}
                </div>
                <button
                  type="submit"
                  className="btn-saas btn-saas-dark btn-saas-rect"
                  style={{ padding: '7px 14px', fontSize: '12px' }}
                >
                  Search
                </button>
              </form>
            </div>
          </div>

          {modCommentsLoading ? (
            <div style={{ textAlign: 'center', padding: '44px 0', color: '#64748B' }}>
              <RefreshCw size={24} color="#F05123" className="animate-spin" style={{ margin: '0 auto 8px auto' }} />
              <p style={{ margin: 0, fontSize: '13px' }}>Loading comments...</p>
            </div>
          ) : modComments.length === 0 ? (
            <div style={{ textAlign: 'center', padding: '48px 0', color: '#64748B', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px dashed #CBD5E1' }}>
              <MessageSquare size={36} color="#CBD5E1" style={{ margin: '0 auto 8px auto' }} />
              <p style={{ fontWeight: 600, color: '#334155', margin: '0 0 4px 0' }}>No comments found</p>
              <p style={{ fontSize: '13px', margin: 0 }}>There are no comments matching your selected filter or search query.</p>
            </div>
          ) : (
            <div className="saas-table-container" style={{ border: 'none', boxShadow: 'none' }}>
              <table className="saas-table">
                <thead>
                  <tr>
                    <th style={{ width: '22%' }}>User</th>
                    <th style={{ width: '34%' }}>Comment</th>
                    <th style={{ width: '24%' }}>Associated Content</th>
                    <th style={{ width: '10%' }}>Date</th>
                    <th style={{ textAlign: 'right', width: '10%' }}>Action</th>
                  </tr>
                </thead>
                <tbody>
                  {modComments.map((c: any) => {
                    const isReel = c.content?.type === 'REEL';
                    return (
                      <tr key={c.id}>
                        <td>
                          <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                            <div style={{ width: '34px', height: '34px', borderRadius: '50%', backgroundColor: '#F1F5F9', border: '1px solid #E2E8F0', overflow: 'hidden', flexShrink: 0 }}>
                              <img 
                                src={c.userPhoto || DEFAULT_PLACEHOLDER} 
                                alt={c.username} 
                                onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                                style={{ width: '100%', height: '100%', objectFit: 'cover' }} 
                              />
                            </div>
                            <div style={{ overflow: 'hidden' }}>
                              <div style={{ fontWeight: 700, fontSize: '13px', color: '#0F172A' }}>{c.name || c.username || 'App User'}</div>
                              <div style={{ fontSize: '11px', color: '#64748B' }}>@{c.username || 'user'}</div>
                            </div>
                          </div>
                        </td>
                        <td>
                          <div style={{ backgroundColor: '#F8FAFC', padding: '8px 12px', borderRadius: '10px', fontSize: '13px', color: '#1E293B', border: '1px solid #F1F5F9', wordBreak: 'break-word' }}>
                            {c.commentText}
                          </div>
                        </td>
                        <td>
                          {c.content ? (
                            <div
                              onClick={() => openContentDetails(c.content)}
                              style={{ display: 'flex', alignItems: 'center', gap: '10px', padding: '6px 8px', borderRadius: '8px', border: '1px solid #E2E8F0', backgroundColor: '#FAFAFA', cursor: 'pointer' }}
                            >
                              <div style={{ width: '40px', height: '40px', borderRadius: '6px', backgroundColor: '#0F172A', overflow: 'hidden', position: 'relative', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
                                {c.content.imageUrl ? (
                                  <img src={c.content.imageUrl} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                                ) : isReel ? (
                                  <Video size={16} color="#94A3B8" />
                                ) : (
                                  <ImageIcon size={16} color="#94A3B8" />
                                )}
                              </div>
                              <div style={{ overflow: 'hidden', flex: 1 }}>
                                <div style={{ display: 'flex', alignItems: 'center', gap: '6px', marginBottom: '2px' }}>
                                  <span style={{ padding: '2px 6px', borderRadius: '4px', fontSize: '9px', fontWeight: 800, backgroundColor: isReel ? '#FFEDD5' : '#D1FAE5', color: isReel ? '#C2410C' : '#047857' }}>
                                    {isReel ? 'REEL' : 'POST'}
                                  </span>
                                  <span style={{ fontSize: '11px', color: '#64748B', fontWeight: 700 }}>#{c.reel_id}</span>
                                </div>
                                <div style={{ fontSize: '11.5px', color: '#334155', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                                  {c.content.caption || '(No caption)'}
                                </div>
                              </div>
                            </div>
                          ) : (
                            <span style={{ fontSize: '12px', color: '#94A3B8' }}>Content #{c.reel_id}</span>
                          )}
                        </td>
                        <td style={{ fontSize: '12px', color: '#64748B', whiteSpace: 'nowrap' }}>
                          {c.created_at ? new Date(c.created_at).toLocaleDateString('en-GB') : 'Recent'}
                        </td>
                        <td style={{ textAlign: 'right' }}>
                          <button
                            onClick={() => handleDeleteComment(c.id, c.reel_id)}
                            className="btn-saas btn-saas-danger-soft btn-saas-rect"
                            style={{ padding: '6px 12px', fontSize: '12px' }}
                          >
                            <Trash2 size={13} /> Delete
                          </button>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>

              {modCommentsTotalPages > 1 && (
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: '20px', paddingTop: '16px', borderTop: '1px solid #F1F5F9' }}>
                  <div style={{ fontSize: '13px', color: '#64748B' }}>
                    Showing page <strong>{modCommentsPage}</strong> of <strong>{modCommentsTotalPages}</strong> ({modCommentsTotal} comments)
                  </div>
                  <div style={{ display: 'flex', gap: '8px' }}>
                    <button
                      disabled={modCommentsPage <= 1}
                      onClick={() => fetchModerationComments(modCommentsPage - 1)}
                      className="btn-saas btn-saas-secondary btn-saas-rect"
                    >
                      <ChevronLeft size={14} /> Previous
                    </button>
                    <button
                      disabled={modCommentsPage >= modCommentsTotalPages}
                      onClick={() => fetchModerationComments(modCommentsPage + 1)}
                      className="btn-saas btn-saas-secondary btn-saas-rect"
                    >
                      Next <ChevronRight size={14} />
                    </button>
                  </div>
                </div>
              )}
            </div>
          )}
        </div>
      )}

      {/* =========================================================
          TAB 5: SHOP INFO & SETTINGS
          ========================================================= */}
      {activeSubTab === 'settings' && (
        <div className="saas-card" style={{ padding: '28px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '22px', gap: '16px', flexWrap: 'wrap' }}>
            <div>
              <h3 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 2px 0' }}>
                Complete Business Details &amp; Location
              </h3>
              <p style={{ fontSize: '12.5px', color: '#64748B', margin: 0 }}>
                Manage shop credentials, opening hours, location coordinates, and account status
              </p>
            </div>
            <button
              onClick={openEditProfileModal}
              className="btn-saas btn-saas-dark btn-saas-rect"
            >
              <Pencil size={13} /> Edit All Information
            </button>
          </div>

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(300px, 1fr))', gap: '16px' }}>
            <div style={{ padding: '16px', backgroundColor: '#F0FDFA', borderRadius: '12px', border: '1.5px solid #99F6E4' }}>
              <div style={{ fontSize: '11px', fontWeight: 700, color: '#0F766E', textTransform: 'uppercase', marginBottom: '4px' }}>MyDD Shop ID / Branch ID</div>
              <div style={{ fontSize: '15px', fontWeight: 700, color: merchant.shopId ? '#0F766E' : '#94A3B8' }}>{merchant.shopId ? `#${merchant.shopId}` : 'Not linked'}</div>
            </div>

            <div style={{ padding: '16px', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px solid #E2E8F0' }}>
              <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase', marginBottom: '4px' }}>Shop Name</div>
              <div style={{ fontSize: '15px', fontWeight: 700, color: '#0F172A' }}>{merchant.username}</div>
            </div>

            <div style={{ padding: '16px', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px solid #E2E8F0' }}>
              <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase', marginBottom: '4px' }}>Category</div>
              <div style={{ fontSize: '15px', fontWeight: 700, color: '#0F172A' }}>{effectiveCategory}</div>
            </div>

            <div style={{ padding: '16px', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px solid #E2E8F0' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '6px' }}>
                <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase' }}>Shop Login Details</div>
                <button
                  type="button"
                  onClick={() => setShowLoginDetails(!showLoginDetails)}
                  style={{ padding: '3px 9px', borderRadius: '8px', fontSize: '11px', fontWeight: 600, backgroundColor: '#FFFFFF', color: '#334155', border: '1px solid #CBD5E1', display: 'inline-flex', alignItems: 'center', gap: '4px' }}
                >
                  {showLoginDetails ? <EyeOff size={12} /> : <Eye size={12} />}
                  {showLoginDetails ? 'Hide' : 'Show'}
                </button>
              </div>
              <div style={{ fontSize: '13.5px', color: '#0F172A', marginBottom: '4px' }}>
                <span style={{ color: '#64748B', fontWeight: 500 }}>Email: </span>
                <strong>{showLoginDetails ? (effectiveEmail || 'N/A') : (effectiveEmail.includes('@') ? `${effectiveEmail.slice(0, 2)}••••@${effectiveEmail.split('@')[1]}` : '••••••••')}</strong>
              </div>
              <div style={{ fontSize: '13.5px', color: '#0F172A' }}>
                <span style={{ color: '#64748B', fontWeight: 500 }}>Password: </span>
                <strong>{showLoginDetails ? (merchant.password || 'Not set') : '••••••••'}</strong>
              </div>
            </div>

            <div style={{ padding: '16px', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px solid #E2E8F0' }}>
              <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase', marginBottom: '4px' }}>Phone Number</div>
              <div style={{ fontSize: '14.5px', fontWeight: 600, color: '#0F172A' }}>{merchant.phoneNumber || 'N/A'}</div>
            </div>

            <div style={{ padding: '16px', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px solid #E2E8F0' }}>
              <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase', marginBottom: '4px' }}>Address &amp; Location</div>
              <div style={{ fontSize: '14px', fontWeight: 600, color: '#0F172A' }}>{merchant.address || merchant.location || 'N/A'}</div>
            </div>

            <div style={{ padding: '16px', backgroundColor: '#F8FAFC', borderRadius: '12px', border: '1px solid #E2E8F0' }}>
              <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase', marginBottom: '4px' }}>Website</div>
              <div style={{ fontSize: '14px', fontWeight: 600, color: '#2563EB' }}>{effectiveWebsite || 'N/A'}</div>
            </div>

            {/* Danger Zone */}
            <div style={{
              gridColumn: '1 / -1',
              marginTop: '8px',
              padding: '20px',
              backgroundColor: '#FFF1F2',
              border: '1px solid #FECDD3',
              borderRadius: '14px',
              display: 'flex',
              justifyContent: 'space-between',
              alignItems: 'center',
              flexWrap: 'wrap',
              gap: '16px'
            }}>
              <div>
                <h4 style={{ margin: '0 0 4px 0', fontSize: '15px', fontWeight: 800, color: '#9F1239', display: 'flex', alignItems: 'center', gap: '8px' }}>
                  <AlertTriangle size={18} color="#E11D48" /> Danger Zone: Delete Merchant Shop
                </h4>
                <p style={{ margin: 0, fontSize: '13px', color: '#881337', maxWidth: '650px' }}>
                  Permanently delete this shop profile and all associated data, including {reels?.length || 0} reels, {posts?.length || 0} posts, comments, likes, and followers.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowDeleteShopModal(true)}
                className="btn-saas btn-saas-rect"
                style={{ backgroundColor: '#E11D48', color: '#FFFFFF', padding: '10px 18px' }}
              >
                <Trash2 size={15} /> Delete Shop
              </button>
            </div>
          </div>
        </div>
      )}
        </div>

        {/* ==================== RIGHT COLUMN: SHOP DETAILS SIDEBAR CARD ==================== */}
        <div className="saas-card" style={{ borderRadius: '16px', padding: '20px', display: 'flex', flexDirection: 'column', height: '100%' }}>
          {/* 1. Header: Shop Details + Status Pill */}
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: '14px' }}>
            <h3 style={{ fontSize: '16px', fontWeight: 800, color: '#0F172A', margin: 0 }}>
              Shop Details
            </h3>
            <span className={`status-pill ${statusNormalized}`}>
              {statusNormalized === 'suspended' ? 'Suspended' : statusNormalized === 'deactivated' ? 'Deactivated' : 'Active'}
            </span>
          </div>

          {/* 2. Cover Banner + Change Cover Button + Overlapping Avatar */}
          <div style={{ position: 'relative', marginBottom: '12px' }}>
            <div style={{
              height: '145px',
              width: '100%',
              borderRadius: '12px',
              backgroundColor: '#0F172A',
              overflow: 'hidden',
              position: 'relative'
            }}>
              <img
                src={effectiveCover}
                alt="Shop cover"
                onError={(e) => { e.currentTarget.src = '/placeholder.png'; }}
                style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }}
              />
              <button
                type="button"
                disabled={isUploadingCover}
                onClick={(e) => {
                  e.preventDefault();
                  e.stopPropagation();
                  coverFileRef.current?.click();
                }}
                style={{
                  position: 'absolute',
                  bottom: '10px',
                  right: '10px',
                  backgroundColor: 'rgba(15, 23, 42, 0.82)',
                  color: '#FFFFFF',
                  padding: '5px 11px',
                  borderRadius: '8px',
                  fontSize: '11px',
                  fontWeight: 600,
                  cursor: isUploadingCover ? 'not-allowed' : 'pointer',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '5px',
                  border: '1px solid rgba(255,255,255,0.22)',
                  backdropFilter: 'blur(6px)',
                  zIndex: 10
                }}
              >
                {isUploadingCover ? <RefreshCw size={12} className="animate-spin" /> : <Camera size={12} />}
                {isUploadingCover ? 'Uploading...' : 'Change Cover'}
              </button>
              <input
                ref={coverFileRef}
                type="file"
                accept="image/*"
                disabled={isUploadingCover}
                style={{ display: 'none' }}
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (file) handleFileUpload(file, 'cover');
                  e.target.value = '';
                }}
              />
            </div>

            {/* Overlapping Circular Shop Avatar */}
            <div style={{ position: 'relative', marginTop: '-42px', marginLeft: '14px', width: '72px', height: '72px', zIndex: 10 }}>
              <div style={{
                width: '72px',
                height: '72px',
                borderRadius: '50%',
                border: '3px solid #FFFFFF',
                backgroundColor: '#0F4C81',
                overflow: 'hidden',
                boxShadow: '0 4px 12px rgba(15, 23, 42, 0.16)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center'
              }}>
                <img
                  src={merchant.userPhoto || DEFAULT_PLACEHOLDER}
                  alt={merchant.username}
                  onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                  style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                />
              </div>
              <button
                type="button"
                disabled={isUploadingAvatar}
                onClick={(e) => {
                  e.preventDefault();
                  e.stopPropagation();
                  avatarFileRef.current?.click();
                }}
                style={{
                  position: 'absolute',
                  bottom: '0px',
                  right: '0px',
                  backgroundColor: '#0F172A',
                  color: '#FFFFFF',
                  width: '24px',
                  height: '24px',
                  borderRadius: '50%',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  border: '2px solid #FFFFFF',
                  padding: 0,
                  cursor: isUploadingAvatar ? 'not-allowed' : 'pointer'
                }}
                title="Change Shop Logo"
              >
                {isUploadingAvatar ? <RefreshCw size={10} className="animate-spin" /> : <Camera size={10} />}
              </button>
              <input
                ref={avatarFileRef}
                type="file"
                accept="image/*"
                disabled={isUploadingAvatar}
                style={{ display: 'none' }}
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (file) handleFileUpload(file, 'photo');
                  e.target.value = '';
                }}
              />
            </div>
          </div>

          {/* 3. Shop Name, Category & Bio */}
          <div>
            <h4 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 3px 0' }}>
              {merchant.username || 'Shop Profile'}
            </h4>
            <div style={{ fontSize: '12px', color: '#64748B', fontWeight: 500, display: 'flex', alignItems: 'center', gap: '6px', flexWrap: 'wrap' }}>
              <span>🍴 {effectiveCategory}</span>
              <span style={{ color: '#CBD5E1' }}>•</span>
              <span>⚡ Fast food</span>
            </div>
            <p style={{ fontSize: '12.5px', color: '#475569', lineHeight: 1.5, margin: '8px 0 0 0' }}>
              {effectiveBio || 'Authentic flavors, fresh ingredients, and a great dining experience. From traditional favorites to modern dishes, we serve happiness on every plate.'}
            </p>
          </div>

          {/* 4. Contact Strip (Call | Email | Website) */}
          <div style={{
            display: 'grid',
            gridTemplateColumns: 'repeat(3, minmax(0, 1fr))',
            gap: '8px',
            marginTop: '14px',
            padding: '12px 0',
            borderTop: '1px solid #F1F5F9',
            borderBottom: '1px solid #F1F5F9'
          }}>
            <div style={{ display: 'flex', alignItems: 'flex-start', gap: '7px', minWidth: 0 }}>
              <Phone size={14} color="#2563EB" style={{ marginTop: '2px', flexShrink: 0 }} />
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: '11px', fontWeight: 700, color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }} title={merchant.phoneNumber || '+44 20 7123 4567'}>
                  {merchant.phoneNumber || '+44 20 7123 4567'}
                </div>
                <div style={{ fontSize: '10.5px', color: '#94A3B8', fontWeight: 500 }}>Call</div>
              </div>
            </div>

            <div style={{ display: 'flex', alignItems: 'flex-start', gap: '7px', minWidth: 0 }}>
              <Mail size={14} color="#2563EB" style={{ marginTop: '2px', flexShrink: 0 }} />
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: '11px', fontWeight: 700, color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }} title={effectiveEmail || 'info@mydd.app'}>
                  {effectiveEmail || 'info@mydd.app'}
                </div>
                <div style={{ fontSize: '10.5px', color: '#94A3B8', fontWeight: 500 }}>Email</div>
              </div>
            </div>

            <div style={{ display: 'flex', alignItems: 'flex-start', gap: '7px', minWidth: 0 }}>
              <Globe size={14} color="#2563EB" style={{ marginTop: '2px', flexShrink: 0 }} />
              <div style={{ minWidth: 0 }}>
                {effectiveWebsite ? (
                  <a
                    href={effectiveWebsite.startsWith('http') ? effectiveWebsite : `https://${effectiveWebsite}`}
                    target="_blank"
                    rel="noreferrer"
                    style={{ fontSize: '11px', fontWeight: 700, color: '#0F172A', textDecoration: 'none', display: 'block', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}
                    title={effectiveWebsite}
                  >
                    {effectiveWebsite.replace(/^https?:\/\//, '')}
                  </a>
                ) : (
                  <div style={{ fontSize: '11px', fontWeight: 700, color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                    www.mydd.app
                  </div>
                )}
                <div style={{ fontSize: '10.5px', color: '#94A3B8', fontWeight: 500 }}>Website</div>
              </div>
            </div>
          </div>

          {/* 5. 3 Info Boxes Row (Shop ID | Account ID | Joined) */}
          <div style={{
            display: 'grid',
            gridTemplateColumns: 'repeat(3, minmax(0, 1fr))',
            gap: '7px',
            marginTop: '12px'
          }}>
            <div style={{
              backgroundColor: '#F8FAFC',
              border: '1px solid #E2E8F0',
              borderRadius: '10px',
              padding: '8px 8px',
              display: 'flex',
              alignItems: 'center',
              gap: '6px'
            }}>
              <div style={{
                width: '24px',
                height: '24px',
                borderRadius: '7px',
                backgroundColor: '#DBEAFE',
                color: '#2563EB',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                flexShrink: 0
              }}>
                <Store size={12} />
              </div>
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: '9.5px', color: '#64748B', fontWeight: 600, whiteSpace: 'nowrap' }}>Shop ID</div>
                <div style={{ fontSize: '11.5px', fontWeight: 800, color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                  #{merchant.shopId || merchant.id}
                </div>
              </div>
            </div>

            <div style={{
              backgroundColor: '#F8FAFC',
              border: '1px solid #E2E8F0',
              borderRadius: '10px',
              padding: '8px 8px',
              display: 'flex',
              alignItems: 'center',
              gap: '6px'
            }}>
              <div style={{
                width: '24px',
                height: '24px',
                borderRadius: '7px',
                backgroundColor: '#DBEAFE',
                color: '#2563EB',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                flexShrink: 0
              }}>
                <Users size={12} />
              </div>
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: '9.5px', color: '#64748B', fontWeight: 600, whiteSpace: 'nowrap' }}>Account ID</div>
                <div style={{ fontSize: '11.5px', fontWeight: 800, color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                  #{merchant.id.toString().padStart(4, '0')}
                </div>
              </div>
            </div>

            <div style={{
              backgroundColor: '#F8FAFC',
              border: '1px solid #E2E8F0',
              borderRadius: '10px',
              padding: '8px 8px',
              display: 'flex',
              alignItems: 'center',
              gap: '6px'
            }}>
              <div style={{
                width: '24px',
                height: '24px',
                borderRadius: '7px',
                backgroundColor: '#DBEAFE',
                color: '#2563EB',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                flexShrink: 0
              }}>
                <Calendar size={12} />
              </div>
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: '9.5px', color: '#64748B', fontWeight: 600, whiteSpace: 'nowrap' }}>Joined</div>
                <div style={{ fontSize: '11px', fontWeight: 800, color: '#0F172A', whiteSpace: 'nowrap' }}>
                  {new Date(merchant.created_at || Date.now()).toLocaleDateString('en-GB')}
                </div>
              </div>
            </div>
          </div>

          {/* 6. 3 Mini-Tabs (Location | Working Hours | Social Media) */}
          <div style={{
            display: 'grid',
            gridTemplateColumns: 'repeat(3, minmax(0, 1fr))',
            borderBottom: '1px solid #E2E8F0',
            marginTop: '14px'
          }}>
            {[
              { id: 'location', label: 'Location', icon: MapPin },
              { id: 'hours', label: 'Working Hours', icon: Clock },
              { id: 'social', label: 'Social Media', icon: Globe }
            ].map((mt) => {
              const IconComp = mt.icon;
              const isAct = shopDetailsMiniTab === mt.id;
              return (
                <button
                  key={mt.id}
                  type="button"
                  onClick={() => setShopDetailsMiniTab(mt.id as any)}
                  style={{
                    padding: '9px 4px',
                    background: 'transparent',
                    border: 'none',
                    borderBottom: isAct ? '2px solid #2563EB' : '2px solid transparent',
                    color: isAct ? '#2563EB' : '#64748B',
                    fontWeight: isAct ? 700 : 600,
                    fontSize: '11.5px',
                    display: 'inline-flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    gap: '4px',
                    cursor: 'pointer'
                  }}
                >
                  <IconComp size={12} />
                  {mt.label}
                </button>
              );
            })}
          </div>

          {/* Mini-Tab Content */}
          <div style={{ marginTop: '12px' }}>
            {shopDetailsMiniTab === 'location' && (
              <div style={{
                display: 'grid',
                gridTemplateColumns: '120px minmax(0, 1fr)',
                gap: '12px',
                padding: '10px',
                backgroundColor: '#F8FAFC',
                borderRadius: '12px',
                border: '1px solid #E2E8F0',
                alignItems: 'center'
              }}>
                {/* Stylised Map Thumbnail with Red Pin */}
                <div style={{
                  height: '92px',
                  borderRadius: '8px',
                  backgroundColor: '#E2E8F0',
                  backgroundImage: 'radial-gradient(#CBD5E1 1px, transparent 1px), linear-gradient(135deg, #F1F5F9 0%, #E2E8F0 100%)',
                  backgroundSize: '12px 12px, 100% 100%',
                  position: 'relative',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  overflow: 'hidden',
                  border: '1px solid #CBD5E1'
                }}>
                  <div style={{
                    position: 'absolute',
                    width: '140%',
                    height: '10px',
                    backgroundColor: '#FFFFFF',
                    transform: 'rotate(-28deg)',
                    opacity: 0.85
                  }} />
                  <div style={{
                    position: 'absolute',
                    width: '140%',
                    height: '8px',
                    backgroundColor: '#FFFFFF',
                    transform: 'rotate(42deg)',
                    opacity: 0.85
                  }} />
                  <div style={{
                    width: '30px',
                    height: '30px',
                    borderRadius: '50%',
                    backgroundColor: 'rgba(239, 68, 68, 0.18)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    zIndex: 2
                  }}>
                    <MapPin size={18} color="#EF4444" fill="#EF4444" />
                  </div>
                </div>

                <div style={{ minWidth: 0 }}>
                  <div style={{ fontSize: '12px', fontWeight: 700, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '5px' }}>
                    <MapPin size={12} color="#2563EB" /> Shop Location
                  </div>
                  <div style={{ fontSize: '11.5px', color: '#475569', lineHeight: 1.4, marginTop: '4px', marginBottom: '8px' }}>
                    {merchant.address || merchant.location || '274, Mitcham Rd, London, SW17 9NT'}
                  </div>
                  <a
                    href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(merchant.address || merchant.location || 'London')}`}
                    target="_blank"
                    rel="noreferrer"
                    style={{
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '5px',
                      padding: '5px 10px',
                      borderRadius: '7px',
                      border: '1px solid #CBD5E1',
                      backgroundColor: '#FFFFFF',
                      color: '#2563EB',
                      fontSize: '11px',
                      fontWeight: 700,
                      textDecoration: 'none'
                    }}
                  >
                    <ExternalLink size={11} /> View on Map
                  </a>
                </div>
              </div>
            )}

            {shopDetailsMiniTab === 'hours' && (
              <div style={{
                padding: '12px',
                backgroundColor: '#F8FAFC',
                borderRadius: '12px',
                border: '1px solid #E2E8F0',
                display: 'flex',
                flexDirection: 'column',
                gap: '5px'
              }}>
                {orderedSchedule.map((item, idx) => (
                  <div
                    key={item.day}
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      fontSize: '11.5px',
                      fontWeight: idx === 0 ? 700 : 500,
                      color: idx === 0 ? '#0F172A' : '#475569'
                    }}
                  >
                    <span>{item.day} {idx === 0 ? '(Today)' : ''}</span>
                    <span style={{ color: item.isOpen ? (idx === 0 ? '#16A34A' : '#475569') : '#EF4444' }}>
                      {item.isOpen ? `${item.openTime} - ${item.closeTime}` : 'Closed'}
                    </span>
                  </div>
                ))}
              </div>
            )}

            {shopDetailsMiniTab === 'social' && (
              <div style={{
                padding: '12px',
                backgroundColor: '#F8FAFC',
                borderRadius: '12px',
                border: '1px solid #E2E8F0',
                display: 'flex',
                flexDirection: 'column',
                gap: '8px'
              }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '11.5px', fontWeight: 700, color: '#1E3A8A' }}>Shop Login Credentials</span>
                  <button
                    type="button"
                    onClick={() => setShowLoginDetails(!showLoginDetails)}
                    style={{
                      padding: '3px 8px',
                      borderRadius: '6px',
                      fontSize: '11px',
                      fontWeight: 600,
                      backgroundColor: '#FFFFFF',
                      color: '#334155',
                      border: '1px solid #CBD5E1',
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '4px'
                    }}
                  >
                    {showLoginDetails ? <EyeOff size={11} /> : <Eye size={11} />}
                    {showLoginDetails ? 'Hide' : 'Show'}
                  </button>
                </div>
                <div style={{ fontSize: '12px', color: '#475569' }}>
                  Email: <strong style={{ color: '#0F172A' }}>{showLoginDetails ? (effectiveEmail || 'N/A') : (effectiveEmail.includes('@') ? `${effectiveEmail.slice(0, 2)}••••@${effectiveEmail.split('@')[1]}` : '••••••••')}</strong>
                </div>
                <div style={{ fontSize: '12px', color: '#475569' }}>
                  Password: <strong style={{ color: '#0F172A' }}>{showLoginDetails ? (merchant.password || 'Not set') : '••••••••'}</strong>
                </div>
              </div>
            )}
          </div>

          {/* 7. Features Section + 8. Bottom 2 Action Buttons (Pinned to bottom of card) */}
          <div style={{ marginTop: 'auto', paddingTop: '16px' }}>
            <div style={{ fontSize: '13px', fontWeight: 700, color: '#0F172A', marginBottom: '8px' }}>
              Features
            </div>
            <div style={{
              display: 'grid',
              gridTemplateColumns: 'repeat(4, minmax(0, 1fr))',
              gap: '6px'
            }}>
              {[
                { label: 'Dine-In', icon: '🍴' },
                { label: 'Takeaway', icon: '🛍️' },
                { label: 'Delivery', icon: '🚚' },
                { label: 'Free WiFi', icon: '📶' }
              ].map((feat) => (
                <div
                  key={feat.label}
                  style={{
                    backgroundColor: '#F8FAFC',
                    border: '1px solid #E2E8F0',
                    borderRadius: '8px',
                    padding: '6px 4px',
                    fontSize: '11px',
                    fontWeight: 600,
                    color: '#334155',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    gap: '4px',
                    whiteSpace: 'nowrap'
                  }}
                >
                  <span>{feat.icon}</span>
                  <span>{feat.label}</span>
                </div>
              ))}
            </div>

            <div style={{
              display: 'grid',
              gridTemplateColumns: '1fr 1fr',
              gap: '10px',
              marginTop: '14px'
            }}>
              <button
                type="button"
                onClick={openEditProfileModal}
                style={{
                  padding: '9px 12px',
                  borderRadius: '10px',
                  backgroundColor: '#F8FAFC',
                  color: '#2563EB',
                  border: '1px solid #BFDBFE',
                  fontSize: '12.5px',
                  fontWeight: 700,
                  display: 'inline-flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: '6px'
                }}
              >
                <Pencil size={13} /> Edit Shop
              </button>

              <button
                type="button"
                onClick={() => handleStatusChange(statusNormalized === 'deactivated' ? 'active' : 'deactivated')}
                style={{
                  padding: '9px 12px',
                  borderRadius: '10px',
                  backgroundColor: '#FFF1F2',
                  color: '#E11D48',
                  border: '1px solid #FECDD3',
                  fontSize: '12.5px',
                  fontWeight: 700,
                  display: 'inline-flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: '6px'
                }}
              >
                <Trash2 size={13} /> {statusNormalized === 'deactivated' ? 'Activate Shop' : 'Deactivate Shop'}
              </button>
            </div>
          </div>
        </div>
      </div>

      <MerchantDetailsModals
        {...{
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
        }}
      />
    </div>
  );
}
