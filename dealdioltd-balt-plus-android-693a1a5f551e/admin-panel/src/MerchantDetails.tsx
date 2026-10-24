import React, { useState, useEffect, useRef } from 'react';
import axios from 'axios';
import { 
  ArrowLeft, Store, Users, Video, Image as ImageIcon, Heart, MessageSquare, 
  MapPin, Globe, Clock, ShieldCheck, Plus, Pencil, Trash2, 
  Eye, EyeOff, Upload, AlertCircle, AlertTriangle, CheckCircle, RefreshCw, ExternalLink, X,
  Share2, Search, ChevronLeft, ChevronRight, Calendar, MoreVertical, Camera
} from 'lucide-react';

import { WeeklyHoursEditor, parseOpeningHoursToSchedule } from './WeeklyHoursEditor';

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
  const [contentDetailsTab, setContentDetailsTab] = useState<'likes' | 'comments'>('likes');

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

  // Open dedicated post / reel details modal
  const openContentDetails = (item: any) => {
    setSelectedContent(item);
    setShowContentDetailsModal(true);
    setContentDetailsTab('likes');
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

  const { merchant, stats, posts, reels, followers, recentComments } = data;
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
  const todayItem = orderedSchedule[0] || {
    day: todayName,
    isOpen: true,
    openTime: '10:00 AM',
    closeTime: '10:00 PM',
  };

  const statusNormalized = (merchant.status || 'active').toLowerCase();

  return (
    <div className="fade-in" style={{ paddingBottom: '48px' }} onClick={() => setOpenMenuCardId(null)}>
      {/* =========================================================
          1. TOP HEADER ROW (ABOVE HERO CARD)
          ========================================================= */}
      <div className="merchant-top-header">
        {/* Left: Back Arrow + Circular Shop Logo + Shop Name/Badge + Category/Bio + Account ID/Joined */}
        <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
          <button
            onClick={onBack}
            style={{
              width: '38px',
              height: '38px',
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
            <ArrowLeft size={17} />
          </button>

          {/* Top Small Circular Shop Logo */}
          <div style={{
            width: '54px',
            height: '54px',
            borderRadius: '50%',
            backgroundColor: '#DC2626',
            border: '2px solid #FFFFFF',
            boxShadow: '0 2px 8px rgba(15, 23, 42, 0.1)',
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

          {/* Shop Name, Status Pill, Category Subtitle, and Account ID/Joined */}
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
              <h1 style={{ fontSize: '22px', fontWeight: 800, color: '#0F172A', margin: 0, letterSpacing: '-0.02em', display: 'flex', alignItems: 'center', gap: '6px' }}>
                {merchant.username || 'Shop Profile'}
                {merchant.isVerified && (
                  <span title="Verified Merchant" style={{ display: 'inline-flex' }}>
                    <ShieldCheck size={19} color="#2563EB" />
                  </span>
                )}
              </h1>
              <span className={`status-pill ${statusNormalized}`}>
                {statusNormalized === 'suspended' ? 'Suspended' : statusNormalized === 'deactivated' ? 'Deactivated' : 'Active'}
              </span>
            </div>

            <div style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '12.5px', color: '#64748B', marginTop: '3px', fontWeight: 500, flexWrap: 'wrap' }}>
              <span>🍔 {effectiveCategory}</span>
              <span style={{ color: '#CBD5E1' }}>•</span>
              <span>{effectiveBio ? (effectiveBio.length > 55 ? `${effectiveBio.slice(0, 55)}...` : effectiveBio) : 'Fast Food & Local Deals'}</span>
            </div>

            <div style={{ display: 'flex', alignItems: 'center', gap: '10px', fontSize: '12px', color: '#64748B', marginTop: '3px', flexWrap: 'wrap' }}>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                <Store size={12} color="#64748B" /> Account ID: <strong style={{ color: '#0F172A' }}>#{merchant.id.toString().padStart(4, '0')}</strong>
              </span>
              <span style={{ color: '#CBD5E1' }}>•</span>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                <Calendar size={12} color="#64748B" /> Joined: <strong style={{ color: '#0F172A' }}>{new Date(merchant.created_at || Date.now()).toLocaleDateString('en-GB')}</strong>
              </span>
            </div>
          </div>
        </div>

        {/* Right: Consistent Action Bar */}
        <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
          {statusNormalized !== 'active' && (
            <button
              onClick={handleReactivateAccount}
              disabled={isUpdatingStatus}
              className="btn-saas"
              style={{
                backgroundColor: '#16A34A',
                color: '#FFFFFF',
                boxShadow: '0 2px 6px rgba(22, 163, 74, 0.25)'
              }}
            >
              <CheckCircle size={14} /> Reactivate
            </button>
          )}

          {/* Status Dropdown Pill */}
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

          <button
            onClick={openEditProfileModal}
            className="btn-saas btn-saas-secondary"
          >
            <Pencil size={14} color="#475569" /> Edit Shop Profile
          </button>

          <button
            onClick={() => setShowDeleteShopModal(true)}
            className="btn-saas btn-saas-danger-soft"
          >
            <Trash2 size={14} /> Delete Shop
          </button>
        </div>
      </div>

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
          2. UNIFIED HERO PROFILE CARD (COVER + AVATAR + LOGIN + STATS + WEEKLY HOURS)
          ========================================================= */}
      <div className="saas-card" style={{ padding: '14px', marginBottom: '22px', overflow: 'hidden' }}>
        {/* Cover Banner */}
        <div style={{
          height: '185px',
          width: '100%',
          borderRadius: '14px',
          backgroundColor: '#0F172A',
          overflow: 'hidden',
          position: 'relative'
        }}>
          <img 
            src={effectiveCover} 
            alt="Merchant cover" 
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
              bottom: '12px',
              right: '14px',
              backgroundColor: 'rgba(15, 23, 42, 0.78)',
              color: 'white',
              padding: '7px 14px',
              borderRadius: '10px',
              fontSize: '12px',
              fontWeight: 600,
              cursor: isUploadingCover ? 'not-allowed' : 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '6px',
              border: '1px solid rgba(255,255,255,0.22)',
              backdropFilter: 'blur(6px)',
              boxShadow: '0 2px 8px rgba(0,0,0,0.3)',
              zIndex: 10
            }}
          >
            {isUploadingCover ? <RefreshCw size={13} className="animate-spin" /> : <ImageIcon size={13} />}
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

        {/* 2-Column Body Below Cover */}
        <div className="merchant-hero-body">
          {/* LEFT / CENTER COLUMN */}
          <div style={{ display: 'flex', flexDirection: 'column', minWidth: 0 }}>
            {/* Row 1: Overlapping Circular Avatar on Left + Location on Right */}
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '16px', flexWrap: 'wrap' }}>
              {/* Overlapping Circular Avatar */}
              <div style={{ position: 'relative', marginTop: '-68px', marginLeft: '8px', flexShrink: 0 }}>
                <div style={{
                  width: '106px',
                  height: '106px',
                  borderRadius: '50%',
                  border: '4px solid #FFFFFF',
                  backgroundColor: '#F05123',
                  overflow: 'hidden',
                  boxShadow: '0 6px 16px rgba(15, 23, 42, 0.14)',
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
                    bottom: '4px',
                    right: '4px',
                    backgroundColor: '#0F172A',
                    color: 'white',
                    width: '30px',
                    height: '30px',
                    borderRadius: '50%',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    cursor: isUploadingAvatar ? 'not-allowed' : 'pointer',
                    boxShadow: '0 2px 6px rgba(0,0,0,0.25)',
                    border: '2px solid white',
                    padding: 0,
                    zIndex: 10
                  }}
                  title="Change Shop Logo"
                >
                  {isUploadingAvatar ? <RefreshCw size={13} className="animate-spin" /> : <Camera size={13} />}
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

              {/* Location Block (Right side of Left Column) */}
              <div style={{ display: 'flex', alignItems: 'flex-start', gap: '8px', maxWidth: '340px' }}>
                <MapPin size={15} color="#E11D48" style={{ marginTop: '2px', flexShrink: 0 }} />
                <div>
                  <div style={{ fontSize: '12.5px', fontWeight: 700, color: '#0F172A' }}>Location:</div>
                  <div style={{ fontSize: '12.5px', color: '#475569', lineHeight: 1.4 }}>
                    {merchant.address || merchant.location || 'Johanna St Lower Marsh, London SE1 7RH, UK'}
                  </div>
                </div>
              </div>
            </div>

            {/* Row 2: Shop Login Details Compact Bar */}
            <div style={{
              marginTop: '14px',
              padding: '10px 16px',
              backgroundColor: '#F8FAFC',
              borderRadius: '12px',
              border: '1px solid #E2E8F0',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: '14px',
              flexWrap: 'wrap'
            }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: '18px', flexWrap: 'wrap' }}>
                <div style={{ fontSize: '12.5px', fontWeight: 700, color: '#1E3A8A', display: 'flex', alignItems: 'center', gap: '6px' }}>
                  <ShieldCheck size={15} color="#F05123" />
                  Shop Login Details:
                </div>
                <div style={{ fontSize: '12.5px', color: '#64748B' }}>
                  Email:{' '}
                  <strong style={{ color: '#0F172A', fontWeight: 700 }}>
                    {showLoginDetails
                      ? (effectiveEmail || 'N/A')
                      : (effectiveEmail.includes('@')
                          ? `${effectiveEmail.slice(0, 2)}••••@${effectiveEmail.split('@')[1]}`
                          : '••••••••')}
                  </strong>
                </div>
                <div style={{ fontSize: '12.5px', color: '#64748B' }}>
                  Password:{' '}
                  <strong style={{ color: '#0F172A', fontWeight: 700, letterSpacing: showLoginDetails ? '0.2px' : '1.5px' }}>
                    {showLoginDetails ? (merchant.password || 'Not set') : '••••••••'}
                  </strong>
                </div>
              </div>

              <button
                type="button"
                onClick={() => setShowLoginDetails(!showLoginDetails)}
                style={{
                  padding: '5px 12px',
                  borderRadius: '8px',
                  fontSize: '12px',
                  fontWeight: 600,
                  backgroundColor: '#FFFFFF',
                  color: '#334155',
                  border: '1px solid #E2E8F0',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '5px',
                  boxShadow: '0 1px 2px rgba(15, 23, 42, 0.03)'
                }}
              >
                {showLoginDetails ? <EyeOff size={13} /> : <Eye size={13} />}
                {showLoginDetails ? 'Hide' : 'Show'}
              </button>
            </div>

            {/* Row 3: 3 Modern Statistic Cards (Followers, Short Reels, Posts & Photos) */}
            <div className="merchant-stats-row">
              {/* Stat Card 1: Followers */}
              <div
                onClick={() => setActiveSubTab('followers')}
                style={{
                  backgroundColor: '#FFFFFF',
                  border: '1px solid #E2E8F0',
                  borderRadius: '14px',
                  padding: '14px 16px',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  cursor: 'pointer',
                  boxShadow: '0 1px 3px rgba(15, 23, 42, 0.02)'
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                  <div style={{
                    width: '42px',
                    height: '42px',
                    borderRadius: '50%',
                    backgroundColor: '#F3E8FF',
                    color: '#8B5CF6',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    flexShrink: 0
                  }}>
                    <Users size={19} />
                  </div>
                  <div>
                    <div style={{ fontSize: '12px', color: '#64748B', fontWeight: 500, marginBottom: '2px' }}>Followers</div>
                    <div style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', lineHeight: 1.1 }}>{stats?.followersCount ?? 0}</div>
                  </div>
                </div>
                <div style={{ alignSelf: 'flex-end', fontSize: '11.5px', fontWeight: 700, color: '#16A34A' }}>
                  ↑ {(stats?.followersCount ?? 0) > 0 ? '100%' : '0%'}
                </div>
              </div>

              {/* Stat Card 2: Short Reels */}
              <div
                onClick={() => setActiveSubTab('reels')}
                style={{
                  backgroundColor: '#FFFFFF',
                  border: '1px solid #E2E8F0',
                  borderRadius: '14px',
                  padding: '14px 16px',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  cursor: 'pointer',
                  boxShadow: '0 1px 3px rgba(15, 23, 42, 0.02)'
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                  <div style={{
                    width: '42px',
                    height: '42px',
                    borderRadius: '50%',
                    backgroundColor: '#FFE4E6',
                    color: '#F43F5E',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    flexShrink: 0
                  }}>
                    <Video size={19} />
                  </div>
                  <div>
                    <div style={{ fontSize: '12px', color: '#64748B', fontWeight: 500, marginBottom: '2px' }}>Short Reels</div>
                    <div style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', lineHeight: 1.1 }}>{stats?.reelsCount ?? 0}</div>
                  </div>
                </div>
                <div style={{ alignSelf: 'flex-end', fontSize: '11.5px', fontWeight: 700, color: '#16A34A' }}>
                  ↑ {(stats?.reelsCount ?? 0) > 0 ? '100%' : '0%'}
                </div>
              </div>

              {/* Stat Card 3: Posts & Photos */}
              <div
                onClick={() => setActiveSubTab('posts')}
                style={{
                  backgroundColor: '#FFFFFF',
                  border: '1px solid #E2E8F0',
                  borderRadius: '14px',
                  padding: '14px 16px',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  cursor: 'pointer',
                  boxShadow: '0 1px 3px rgba(15, 23, 42, 0.02)'
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                  <div style={{
                    width: '42px',
                    height: '42px',
                    borderRadius: '50%',
                    backgroundColor: '#D1FAE5',
                    color: '#10B981',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    flexShrink: 0
                  }}>
                    <ImageIcon size={19} />
                  </div>
                  <div>
                    <div style={{ fontSize: '12px', color: '#64748B', fontWeight: 500, marginBottom: '2px' }}>Posts &amp; Photos</div>
                    <div style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', lineHeight: 1.1 }}>{stats?.postsCount ?? 0}</div>
                  </div>
                </div>
                <div style={{ alignSelf: 'flex-end', fontSize: '11.5px', fontWeight: 700, color: '#16A34A' }}>
                  ↑ {(stats?.postsCount ?? 0) > 0 ? '100%' : '0%'}
                </div>
              </div>
            </div>
          </div>

          {/* RIGHT COLUMN: Open Today + Website Link + Weekly Opening Hours Card */}
          <div style={{ display: 'flex', flexDirection: 'column', borderLeft: '1px solid #F1F5F9', paddingLeft: '20px' }}>
            {/* Header Row: Open Today + Website */}
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: '10px', marginBottom: '10px', flexWrap: 'wrap' }}>
              <div style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', fontSize: '12.5px' }}>
                <Clock size={14} color="#1E3A8A" />
                <span style={{ fontWeight: 700, color: todayItem.isOpen ? '#1E3A8A' : '#EF4444' }}>
                  {todayItem.isOpen ? 'Open :' : 'Closed :'}
                </span>
                <span style={{ fontWeight: 600, color: '#334155' }}>
                  {todayItem.isOpen ? `${todayItem.openTime} - ${todayItem.closeTime} (Today)` : 'Closed (Today)'}
                </span>
              </div>

              {effectiveWebsite ? (
                <a
                  href={effectiveWebsite.startsWith('http') ? effectiveWebsite : `https://${effectiveWebsite}`}
                  target="_blank"
                  rel="noreferrer"
                  style={{ fontSize: '12.5px', color: '#2563EB', textDecoration: 'none', display: 'inline-flex', alignItems: 'center', gap: '4px', fontWeight: 600 }}
                >
                  <Globe size={13} /> Website <ExternalLink size={11} />
                </a>
              ) : (
                <button
                  type="button"
                  onClick={openEditProfileModal}
                  style={{ background: 'none', border: 'none', padding: 0, fontSize: '12.5px', color: '#2563EB', display: 'inline-flex', alignItems: 'center', gap: '4px', fontWeight: 600 }}
                >
                  <Globe size={13} /> Website <ExternalLink size={11} />
                </button>
              )}
            </div>

            {/* Weekly Opening Hours Card */}
            <div style={{
              backgroundColor: '#F8FAFC',
              borderRadius: '12px',
              border: '1px solid #E2E8F0',
              padding: '12px 16px'
            }}>
              <div style={{
                fontSize: '12px',
                fontWeight: 700,
                color: '#1E3A8A',
                display: 'flex',
                alignItems: 'center',
                gap: '6px',
                marginBottom: '10px'
              }}>
                <Calendar size={13} color="#2563EB" />
                Weekly Opening Hours
              </div>

              <div style={{ display: 'flex', flexDirection: 'column', gap: '5px' }}>
                {orderedSchedule.map((item, idx) => (
                  <div
                    key={item.day}
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      fontSize: '12px',
                      fontWeight: idx === 0 ? 700 : 500,
                      color: idx === 0 ? '#0F172A' : '#475569'
                    }}
                  >
                    <span>{item.day}</span>
                    <span style={{ color: item.isOpen ? (idx === 0 ? '#0F172A' : '#475569') : '#EF4444' }}>
                      {item.isOpen ? `${item.openTime} - ${item.closeTime}` : 'Closed'}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* =========================================================
          3. CLEAN SAAS TAB NAVIGATION BAR
          ========================================================= */}
      <div style={{
        display: 'flex',
        alignItems: 'center',
        borderBottom: '1px solid #E2E8F0',
        marginBottom: '22px',
        gap: '6px',
        overflowX: 'auto'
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
                padding: '12px 18px',
                backgroundColor: 'transparent',
                border: 'none',
                borderBottom: isActive ? '2.5px solid #F43F5E' : '2.5px solid transparent',
                color: isActive ? '#F43F5E' : '#64748B',
                fontWeight: isActive ? 700 : 600,
                fontSize: '13.5px',
                cursor: 'pointer',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '8px',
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

      {/* =========================================================
          TAB 1: SHOP REELS GRID
          ========================================================= */}
      {activeSubTab === 'reels' && (
        <div>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '18px', gap: '16px', flexWrap: 'wrap' }}>
            <div>
              <h3 style={{ fontSize: '18px', fontWeight: 800, color: '#0F172A', margin: '0 0 2px 0' }}>
                Shop Reels ({reels?.length || 0})
              </h3>
              <p style={{ fontSize: '12.5px', color: '#64748B', margin: 0 }}>
                Manage and moderate your shop reels
              </p>
            </div>
            <button
              onClick={() => {
                setContentType('REEL');
                setShowAddContentModal(true);
              }}
              className="btn-saas btn-saas-primary btn-saas-rect"
              style={{ padding: '9px 18px' }}
            >
              <Upload size={14} /> Upload Reel
            </button>
          </div>

          {reels?.length === 0 ? (
            <div className="saas-card" style={{ padding: '56px 24px', textAlign: 'center', color: '#64748B' }}>
              <Video size={42} color="#CBD5E1" style={{ margin: '0 auto 12px auto' }} />
              <p style={{ fontWeight: 700, fontSize: '15px', margin: '0 0 6px 0', color: '#1E293B' }}>No reels uploaded yet</p>
              <p style={{ fontSize: '13px', margin: '0 0 18px 0' }}>Click the "Upload Reel" button above to publish this shop's first short video.</p>
              <button
                onClick={() => {
                  setContentType('REEL');
                  setShowAddContentModal(true);
                }}
                className="btn-saas btn-saas-primary"
              >
                <Plus size={15} /> Upload First Reel
              </button>
            </div>
          ) : (
            <div className="reels-grid">
              {reels.map((item: any) => {
                const isAdminUnpub = item.adminPublished === false || item.status === 'unpublished_by_admin';
                const isShopUnpub = !isAdminUnpub && (item.shopPublished === false || item.status === 'unpublished_by_shop');
                const isRemoved = item.status === 'removed';
                const likeCount = item.likesCount !== undefined ? item.likesCount : (parseInt(item.likes, 10) || 0);
                const commentCount = item.commentsCount !== undefined ? item.commentsCount : (parseInt(item.comments, 10) || 0);
                const shareCount = item.sharesCount !== undefined ? item.sharesCount : (parseInt(item.shares, 10) || 0);
                const viewsCount = item.viewsCount !== undefined ? item.viewsCount : (item.views !== undefined ? item.views : Math.max(likeCount * 4 + commentCount * 3, 0));
                const createdDate = new Date(item.created_at || Date.now());
                const dateFormatted = createdDate.toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });
                const timeFormatted = createdDate.toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit', hour12: true });

                const captionLines = (item.caption || '').split('\n').filter(Boolean);
                const primaryTitle = captionLines[0] || item.caption || 'Untitled Shop Reel';
                const secondarySubtitle = captionLines[1] || item.musicName || effectiveCategory || 'Fresh • Hot • Tasty';

                return (
                  <div key={item.id} className="saas-card saas-card-hover" style={{ overflow: 'hidden', display: 'flex', flexDirection: 'column', position: 'relative' }}>
                    {/* Thumbnail Header */}
                    <div
                      onClick={() => openContentDetails(item)}
                      style={{ height: '185px', backgroundColor: '#0F172A', position: 'relative', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', overflow: 'hidden' }}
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
                          <Video size={38} />
                          <span style={{ fontSize: '11px', fontWeight: 600 }}>Reel Video</span>
                        </div>
                      )}

                      {/* Top-Left Status Pill */}
                      <span style={{
                        position: 'absolute',
                        top: '12px',
                        left: '12px',
                        padding: '4px 10px',
                        borderRadius: '999px',
                        fontSize: '11px',
                        fontWeight: 700,
                        backgroundColor: isRemoved ? '#EF4444' : isAdminUnpub ? '#DC2626' : isShopUnpub ? '#D97706' : '#16A34A',
                        color: '#FFFFFF',
                        boxShadow: '0 2px 6px rgba(0,0,0,0.2)'
                      }}>
                        {isRemoved ? 'Removed' : isAdminUnpub ? 'Unpublished (Admin)' : isShopUnpub ? 'Unpublished (Shop)' : 'Published'}
                      </span>

                      {/* Top-Right Reel ID Pill */}
                      <span style={{
                        position: 'absolute',
                        top: '12px',
                        right: '12px',
                        padding: '4px 9px',
                        borderRadius: '8px',
                        fontSize: '10.5px',
                        fontWeight: 700,
                        backgroundColor: 'rgba(15, 23, 42, 0.78)',
                        color: '#F8FAFC',
                        backdropFilter: 'blur(4px)'
                      }}>
                        #REEL-{item.id}
                      </span>

                      {/* Bottom-Right Duration Badge */}
                      <span style={{
                        position: 'absolute',
                        bottom: '10px',
                        right: '12px',
                        padding: '3px 8px',
                        borderRadius: '6px',
                        fontSize: '10.5px',
                        fontWeight: 700,
                        backgroundColor: 'rgba(15, 23, 42, 0.82)',
                        color: '#FFFFFF'
                      }}>
                        {item.duration || '00:30'}
                      </span>
                    </div>

                    {/* Card Content Body */}
                    <div style={{ padding: '14px 16px', flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
                      {/* Title + Subtitle + 3-dots Action Dropdown */}
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '8px', position: 'relative' }}>
                        <div style={{ minWidth: 0, flex: 1 }} onClick={() => openContentDetails(item)}>
                          <div style={{
                            fontSize: '15px',
                            fontWeight: 700,
                            color: '#0F172A',
                            whiteSpace: 'nowrap',
                            overflow: 'hidden',
                            textOverflow: 'ellipsis',
                            cursor: 'pointer'
                          }} title={item.caption}>
                            {primaryTitle}
                          </div>
                          <div style={{
                            fontSize: '12px',
                            color: '#64748B',
                            marginTop: '2px',
                            whiteSpace: 'nowrap',
                            overflow: 'hidden',
                            textOverflow: 'ellipsis'
                          }}>
                            {secondarySubtitle}
                          </div>
                        </div>

                        {/* 3-Dots Menu Trigger */}
                        <div style={{ position: 'relative' }} onClick={(e) => e.stopPropagation()}>
                          <button
                            type="button"
                            onClick={() => setOpenMenuCardId(openMenuCardId === item.id ? null : item.id)}
                            style={{
                              width: '28px',
                              height: '28px',
                              borderRadius: '8px',
                              border: 'none',
                              backgroundColor: openMenuCardId === item.id ? '#F1F5F9' : 'transparent',
                              color: '#64748B',
                              display: 'flex',
                              alignItems: 'center',
                              justifyContent: 'center'
                            }}
                            title="Reel Actions"
                          >
                            <MoreVertical size={16} />
                          </button>

                          {openMenuCardId === item.id && (
                            <div style={{
                              position: 'absolute',
                              top: '32px',
                              right: 0,
                              width: '185px',
                              backgroundColor: '#FFFFFF',
                              borderRadius: '12px',
                              border: '1px solid #E2E8F0',
                              boxShadow: '0 10px 25px rgba(15, 23, 42, 0.14)',
                              padding: '6px',
                              zIndex: 40
                            }}>
                              <button
                                onClick={() => { setOpenMenuCardId(null); openContentDetails(item); }}
                                style={{ width: '100%', padding: '8px 10px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '12.5px', fontWeight: 600, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                              >
                                <Eye size={14} color="#2563EB" /> View Engagement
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

                      {/* Stats & Date/Time Footer Row (Matches Mockup) */}
                      <div style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'flex-end',
                        marginTop: '14px',
                        paddingTop: '10px',
                        borderTop: '1px solid #F1F5F9'
                      }}>
                        <div
                          onClick={() => openContentDetails(item)}
                          style={{ display: 'flex', alignItems: 'center', gap: '14px', fontSize: '12px', fontWeight: 600, color: '#475569', cursor: 'pointer' }}
                        >
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }} title="Views">
                            <Eye size={13} color="#64748B" /> {viewsCount}
                          </span>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }} title="Likes">
                            <Heart size={13} color="#EF4444" fill="#EF4444" /> {likeCount}
                          </span>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }} title="Comments">
                            <MessageSquare size={13} color="#64748B" /> {commentCount}
                          </span>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }} title="Shares">
                            <Share2 size={13} color="#64748B" /> {shareCount}
                          </span>
                        </div>

                        <div style={{ textAlign: 'right', lineHeight: 1.3 }}>
                          <div style={{ fontSize: '11px', fontWeight: 600, color: '#64748B' }}>{dateFormatted}</div>
                          <div style={{ fontSize: '10.5px', color: '#94A3B8' }}>{timeFormatted}</div>
                        </div>
                      </div>

                      {/* Quick Action Buttons Row */}
                      <div style={{ display: 'flex', gap: '6px', marginTop: '10px', paddingTop: '10px', borderTop: '1px solid #F8FAFC' }}>
                        <button
                          onClick={() => openContentDetails(item)}
                          style={{
                            flex: 1.3,
                            padding: '6px 10px',
                            backgroundColor: '#F8FAFC',
                            color: '#0F172A',
                            border: '1px solid #E2E8F0',
                            borderRadius: '8px',
                            fontSize: '11.5px',
                            fontWeight: 600,
                            display: 'inline-flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            gap: '5px'
                          }}
                        >
                          <Eye size={12} color="#2563EB" /> Details
                        </button>
                        <button
                          onClick={() => handleTogglePublish(item)}
                          style={{
                            flex: 1,
                            padding: '6px 10px',
                            backgroundColor: isAdminUnpub ? '#DCFCE7' : '#FEF3C7',
                            color: isAdminUnpub ? '#166534' : '#92400E',
                            border: 'none',
                            borderRadius: '8px',
                            fontSize: '11.5px',
                            fontWeight: 700,
                            display: 'inline-flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            gap: '4px'
                          }}
                        >
                          {isAdminUnpub ? <Eye size={12} /> : <EyeOff size={12} />}
                          {isAdminUnpub ? 'Publish' : 'Unpublish'}
                        </button>
                        <button
                          onClick={() => {
                            setEditingContent({ ...item });
                            setShowEditContentModal(true);
                          }}
                          style={{ padding: '6px 9px', backgroundColor: '#F1F5F9', color: '#334155', border: 'none', borderRadius: '8px' }}
                          title="Edit Reel"
                        >
                          <Pencil size={13} />
                        </button>
                        <button
                          onClick={() => handleDeleteContent(item.id)}
                          style={{ padding: '6px 9px', backgroundColor: '#FFE4E6', color: '#E11D48', border: 'none', borderRadius: '8px' }}
                          title="Delete Reel"
                        >
                          <Trash2 size={13} />
                        </button>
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
        <div>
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
            <div className="reels-grid">
              {posts.map((item: any) => {
                const isAdminUnpub = item.adminPublished === false || item.status === 'unpublished_by_admin';
                const isShopUnpub = !isAdminUnpub && (item.shopPublished === false || item.status === 'unpublished_by_shop');
                const isRemoved = item.status === 'removed';
                const likeCount = item.likesCount !== undefined ? item.likesCount : (parseInt(item.likes, 10) || 0);
                const commentCount = item.commentsCount !== undefined ? item.commentsCount : (parseInt(item.comments, 10) || 0);
                const shareCount = item.sharesCount !== undefined ? item.sharesCount : (parseInt(item.shares, 10) || 0);
                const viewsCount = item.viewsCount !== undefined ? item.viewsCount : Math.max(likeCount * 3 + commentCount * 2, 0);
                const createdDate = new Date(item.created_at || Date.now());
                const dateFormatted = createdDate.toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });
                const timeFormatted = createdDate.toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit', hour12: true });

                const captionLines = (item.caption || '').split('\n').filter(Boolean);
                const primaryTitle = captionLines[0] || item.caption || 'Untitled Shop Post';
                const secondarySubtitle = captionLines[1] || effectiveCategory || 'Photo Post';

                return (
                  <div key={item.id} className="saas-card saas-card-hover" style={{ overflow: 'hidden', display: 'flex', flexDirection: 'column' }}>
                    <div
                      onClick={() => openContentDetails(item)}
                      style={{ height: '185px', backgroundColor: '#F1F5F9', position: 'relative', cursor: 'pointer', overflow: 'hidden' }}
                    >
                      <img
                        src={item.imageUrl || item.videoUrl || DEFAULT_PLACEHOLDER}
                        alt={primaryTitle}
                        style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                        onError={(e: any) => { e.target.src = DEFAULT_PLACEHOLDER; }}
                      />

                      <span style={{
                        position: 'absolute',
                        top: '12px',
                        left: '12px',
                        padding: '4px 10px',
                        borderRadius: '999px',
                        fontSize: '11px',
                        fontWeight: 700,
                        backgroundColor: isRemoved ? '#EF4444' : isAdminUnpub ? '#DC2626' : isShopUnpub ? '#D97706' : '#16A34A',
                        color: '#FFFFFF'
                      }}>
                        {isRemoved ? 'Removed' : isAdminUnpub ? 'Unpublished (Admin)' : isShopUnpub ? 'Unpublished (Shop)' : 'Published'}
                      </span>

                      <span style={{
                        position: 'absolute',
                        top: '12px',
                        right: '12px',
                        padding: '4px 9px',
                        borderRadius: '8px',
                        fontSize: '10.5px',
                        fontWeight: 700,
                        backgroundColor: 'rgba(15, 23, 42, 0.78)',
                        color: '#F8FAFC'
                      }}>
                        #POST-{item.id}
                      </span>
                    </div>

                    <div style={{ padding: '14px 16px', flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
                      <div>
                        <div style={{ fontSize: '15px', fontWeight: 700, color: '#0F172A', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }} title={item.caption}>
                          {primaryTitle}
                        </div>
                        <div style={{ fontSize: '12px', color: '#64748B', marginTop: '2px', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                          {secondarySubtitle}
                        </div>
                      </div>

                      <div style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'flex-end',
                        marginTop: '14px',
                        paddingTop: '10px',
                        borderTop: '1px solid #F1F5F9'
                      }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '14px', fontSize: '12px', fontWeight: 600, color: '#475569' }}>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                            <Eye size={13} color="#64748B" /> {viewsCount}
                          </span>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                            <Heart size={13} color="#EF4444" fill="#EF4444" /> {likeCount}
                          </span>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                            <MessageSquare size={13} color="#64748B" /> {commentCount}
                          </span>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                            <Share2 size={13} color="#64748B" /> {shareCount}
                          </span>
                        </div>

                        <div style={{ textAlign: 'right', lineHeight: 1.3 }}>
                          <div style={{ fontSize: '11px', fontWeight: 600, color: '#64748B' }}>{dateFormatted}</div>
                          <div style={{ fontSize: '10.5px', color: '#94A3B8' }}>{timeFormatted}</div>
                        </div>
                      </div>

                      <div style={{ display: 'flex', gap: '6px', marginTop: '10px', paddingTop: '10px', borderTop: '1px solid #F8FAFC' }}>
                        <button
                          onClick={() => openContentDetails(item)}
                          style={{
                            flex: 1.3,
                            padding: '6px 10px',
                            backgroundColor: '#F8FAFC',
                            color: '#0F172A',
                            border: '1px solid #E2E8F0',
                            borderRadius: '8px',
                            fontSize: '11.5px',
                            fontWeight: 600,
                            display: 'inline-flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            gap: '5px'
                          }}
                        >
                          <Eye size={12} color="#2563EB" /> Details
                        </button>
                        <button
                          onClick={() => handleTogglePublish(item)}
                          style={{
                            flex: 1,
                            padding: '6px 10px',
                            backgroundColor: isAdminUnpub ? '#DCFCE7' : '#FEF3C7',
                            color: isAdminUnpub ? '#166534' : '#92400E',
                            border: 'none',
                            borderRadius: '8px',
                            fontSize: '11.5px',
                            fontWeight: 700,
                            display: 'inline-flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            gap: '4px'
                          }}
                        >
                          {isAdminUnpub ? <Eye size={12} /> : <EyeOff size={12} />}
                          {isAdminUnpub ? 'Publish' : 'Unpublish'}
                        </button>
                        <button
                          onClick={() => {
                            setEditingContent({ ...item });
                            setShowEditContentModal(true);
                          }}
                          style={{ padding: '6px 9px', backgroundColor: '#F1F5F9', color: '#334155', border: 'none', borderRadius: '8px' }}
                          title="Edit Post"
                        >
                          <Pencil size={13} />
                        </button>
                        <button
                          onClick={() => handleDeleteContent(item.id)}
                          style={{ padding: '6px 9px', backgroundColor: '#FFE4E6', color: '#E11D48', border: 'none', borderRadius: '8px' }}
                          title="Delete Post"
                        >
                          <Trash2 size={13} />
                        </button>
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
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Shop Name *</label>
                  <input type="text" value={editUsername} onChange={(e) => setEditUsername(e.target.value)} required placeholder="e.g. Morley's Chicken" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Business Category</label>
                  <input type="text" value={editCategory} onChange={(e) => setEditCategory(e.target.value)} placeholder="e.g. Chicken Burger" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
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
                  <input type="text" value={editWebsite} onChange={(e) => setEditWebsite(e.target.value)} placeholder="e.g. www.mcdonalds.com" style={{ width: '100%', padding: '10px 14px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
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
                    {suggestions.map((item, idx) => (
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
                {searchResults.map((res, idx) => (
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
              {presetLocations.map((item, idx) => (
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
                <div style={{ display: 'flex', borderBottom: '1px solid #E2E8F0', padding: '0 20px', backgroundColor: '#F8FAFC' }}>
                  <button
                    onClick={() => setContentDetailsTab('likes')}
                    style={{
                      padding: '14px 20px',
                      backgroundColor: 'transparent',
                      border: 'none',
                      borderBottom: contentDetailsTab === 'likes' ? '2.5px solid #EF4444' : '2.5px solid transparent',
                      color: contentDetailsTab === 'likes' ? '#EF4444' : '#64748B',
                      fontWeight: 700,
                      fontSize: '13.5px',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '8px'
                    }}
                  >
                    <Heart size={15} fill={contentDetailsTab === 'likes' ? '#EF4444' : 'none'} color="#EF4444" />
                    Likes ({contentLikesTotal})
                  </button>

                  <button
                    onClick={() => setContentDetailsTab('comments')}
                    style={{
                      padding: '14px 20px',
                      backgroundColor: 'transparent',
                      border: 'none',
                      borderBottom: contentDetailsTab === 'comments' ? '2.5px solid #2563EB' : '2.5px solid transparent',
                      color: contentDetailsTab === 'comments' ? '#2563EB' : '#64748B',
                      fontWeight: 700,
                      fontSize: '13.5px',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '8px'
                    }}
                  >
                    <MessageSquare size={15} color="#2563EB" />
                    Comments ({contentCommentsTotal})
                  </button>
                </div>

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
    </div>
  );
}
