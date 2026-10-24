import React, { useState, useEffect, useRef } from 'react';
import axios from 'axios';
import { 
  Users, Video, AlertCircle, Trash2, CheckCircle, Store, LogOut, Tag, Plus, 
  Utensils, Search, Pencil, Eye, EyeOff, Upload, RefreshCw, AlertTriangle, X,
  LayoutDashboard, Bell, Settings as SettingsIcon, ChevronDown, ChevronLeft,
  ChevronRight, Menu, ShieldCheck, Image as ImageIcon, Globe,
  MapPin, Sparkles, ArrowUpRight, Play, Clock, Check
} from 'lucide-react';
import './App.css';
import { MerchantDetailsView } from './MerchantDetails';
import { WeeklyHoursEditor, parseOpeningHoursToSchedule } from './WeeklyHoursEditor';

const API_BASE = window.location.origin.includes('localhost:5173') 
  ? 'http://localhost:3001/api' 
  : (window.location.origin.includes('localhost') ? `${window.location.origin}/api` : '/api');

const DEFAULT_PLACEHOLDER = '/placeholder.png';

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

// =========================================================
// LOGIN SCREEN (MODERN SAAS LOGIN)
// =========================================================
function Login({ onLogin }: { onLogin: (token: string) => void }) {
  const [username, setUsername] = useState('admin');
  const [password, setPassword] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    setLoading(true);
    try {
      const res = await axios.post(`${API_BASE}/auth/admin-login`, {
        username: username.trim(),
        password: password.trim()
      });
      if (res.data && res.data.token) {
        onLogin(res.data.token);
      } else {
        setError('Invalid admin credentials');
      }
    } catch (err: any) {
      setError(err.response?.data?.message || err.response?.data?.error || 'Invalid admin credentials');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div style={{
      minHeight: '100vh',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: 'radial-gradient(circle at top left, #1E293B 0%, #0B1120 60%, #090D16 100%)',
      padding: '24px'
    }}>
      <div style={{
        width: '100%',
        maxWidth: '430px',
        backgroundColor: '#FFFFFF',
        borderRadius: '20px',
        padding: '38px 34px',
        boxShadow: '0 25px 60px rgba(0, 0, 0, 0.45)',
        border: '1px solid rgba(255,255,255,0.1)'
      }}>
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', marginBottom: '28px' }}>
          <div className="saas-brand-logo" style={{ width: '52px', height: '52px', borderRadius: '14px', marginBottom: '14px' }}>
            <Play size={24} fill="white" color="white" style={{ marginLeft: '2px' }} />
          </div>
          <h1 style={{ fontSize: '23px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
            B/alt Reels Admin
          </h1>
          <p style={{ fontSize: '13px', color: '#64748B', margin: 0, fontWeight: 500 }}>
            Sign in to manage merchants, reels, deals &amp; moderation
          </p>
        </div>

        {error && (
          <div style={{
            padding: '11px 14px',
            borderRadius: '10px',
            backgroundColor: '#FFF1F2',
            border: '1px solid #FECDD3',
            color: '#E11D48',
            fontSize: '13px',
            fontWeight: 600,
            marginBottom: '18px',
            display: 'flex',
            alignItems: 'center',
            gap: '8px'
          }}>
            <AlertCircle size={16} />
            <span>{error}</span>
          </div>
        )}

        <form onSubmit={handleSubmit}>
          <div style={{ marginBottom: '16px' }}>
            <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>
              Admin Username / Email
            </label>
            <input
              type="text"
              value={username}
              onChange={(e) => setUsername(e.target.value)}
              placeholder="admin"
              required
              style={{
                width: '100%',
                padding: '11px 14px',
                borderRadius: '10px',
                border: '1px solid #CBD5E1',
                fontSize: '14px',
                color: '#0F172A',
                backgroundColor: '#F8FAFC'
              }}
            />
          </div>

          <div style={{ marginBottom: '22px' }}>
            <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>
              Password
            </label>
            <div style={{ position: 'relative' }}>
              <input
                type={showPass ? 'text' : 'password'}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••"
                required
                style={{
                  width: '100%',
                  padding: '11px 40px 11px 14px',
                  borderRadius: '10px',
                  border: '1px solid #CBD5E1',
                  fontSize: '14px',
                  color: '#0F172A',
                  backgroundColor: '#F8FAFC'
                }}
              />
              <button
                type="button"
                onClick={() => setShowPass(!showPass)}
                style={{
                  position: 'absolute',
                  right: '10px',
                  top: '50%',
                  transform: 'translateY(-50%)',
                  background: 'none',
                  border: 'none',
                  color: '#64748B',
                  padding: '4px',
                  display: 'flex',
                  alignItems: 'center'
                }}
              >
                {showPass ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            </div>
          </div>

          <button
            type="submit"
            disabled={loading}
            className="btn-saas btn-saas-primary btn-saas-rect"
            style={{ width: '100%', padding: '12px', fontSize: '14px', fontWeight: 700 }}
          >
            {loading ? 'Signing in...' : 'Sign In to Dashboard'}
          </button>
        </form>
      </div>
    </div>
  );
}

// =========================================================
// REDESIGNED SHOP CARD FOR MERCHANT LIST
// =========================================================
function ShopCard({
  shop,
  onSelect,
  onEdit,
  onDelete
}: {
  shop: any;
  onSelect: () => void;
  onEdit: () => void;
  onDelete: () => void;
}) {
  const [showCredentials, setShowCredentials] = useState(false);
  const [showAllHours, setShowAllHours] = useState(false);
  const parsedBio = parseBioMetadata(shop.bio || '');
  const effectiveCover = shop.coverImage || shop.cover || parsedBio.coverImage || DEFAULT_PLACEHOLDER;
  const effectiveCategory = shop.category || parsedBio.category || 'Restaurant & Cafe';
  const effectiveBio = parsedBio.bio || shop.bio || '';
  const effectiveWebsite = shop.website || parsedBio.website || '';
  const effectiveEmail = shop.email || parsedBio.email || '';

  const fullSchedule = parseOpeningHoursToSchedule(shop.openingHours);
  const dayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  const todayName = dayNames[new Date().getDay()];
  const todayIdx = fullSchedule.findIndex((d) => d.day.toLowerCase() === todayName.toLowerCase());
  const orderedSchedule = todayIdx >= 0 ? [...fullSchedule.slice(todayIdx), ...fullSchedule.slice(0, todayIdx)] : fullSchedule;
  const todayItem = orderedSchedule[0] || { day: todayName, isOpen: true, openTime: '10:00 AM', closeTime: '10:00 PM' };

  const statusNormalized = (shop.status || 'active').toLowerCase();

  return (
    <div
      onClick={onSelect}
      className="saas-card saas-card-hover"
      style={{
        overflow: 'hidden',
        display: 'flex',
        flexDirection: 'column',
        cursor: 'pointer',
        position: 'relative'
      }}
    >
      {/* Top Cover Banner */}
      <div style={{ height: '128px', width: '100%', backgroundColor: '#0F172A', position: 'relative', overflow: 'hidden' }}>
        <img
          src={effectiveCover}
          alt={shop.username}
          onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
          style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }}
        />
        <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(to top, rgba(15,23,42,0.55), rgba(15,23,42,0.05))' }} />

        {/* Top-Left Category Badge */}
        <span style={{
          position: 'absolute',
          top: '12px',
          left: '12px',
          padding: '4px 10px',
          borderRadius: '999px',
          fontSize: '11px',
          fontWeight: 700,
          backgroundColor: 'rgba(15, 23, 42, 0.78)',
          color: '#FFFFFF',
          backdropFilter: 'blur(4px)'
        }}>
          🍔 {effectiveCategory}
        </span>

        {/* Top-Right Status Pill */}
        <span
          className={`status-pill ${statusNormalized}`}
          style={{ position: 'absolute', top: '12px', right: '12px', boxShadow: '0 2px 6px rgba(0,0,0,0.15)' }}
        >
          {statusNormalized === 'suspended' ? 'Suspended' : statusNormalized === 'deactivated' ? 'Deactivated' : 'Active'}
        </span>
      </div>

      {/* Card Body */}
      <div style={{ padding: '0 18px 18px 18px', flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
        <div>
          {/* Overlapping Avatar + Quick Actions */}
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end', marginTop: '-30px', marginBottom: '12px', position: 'relative', zIndex: 2 }}>
            <div style={{
              width: '62px',
              height: '62px',
              borderRadius: '50%',
              border: '3px solid #FFFFFF',
              backgroundColor: '#F05123',
              overflow: 'hidden',
              boxShadow: '0 4px 10px rgba(15, 23, 42, 0.12)',
              flexShrink: 0
            }}>
              <img
                src={shop.userPhoto || DEFAULT_PLACEHOLDER}
                alt={shop.username}
                onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                style={{ width: '100%', height: '100%', objectFit: 'cover' }}
              />
            </div>

            <div style={{ display: 'flex', gap: '6px' }} onClick={(e) => e.stopPropagation()}>
              <button
                type="button"
                onClick={onEdit}
                className="btn-saas btn-saas-secondary btn-saas-rect"
                style={{ padding: '6px 10px', fontSize: '12px' }}
                title="Edit Shop Profile"
              >
                <Pencil size={13} /> Edit
              </button>
              <button
                type="button"
                onClick={onDelete}
                className="btn-saas btn-saas-danger-soft btn-saas-rect"
                style={{ padding: '6px 9px', fontSize: '12px' }}
                title="Delete Shop"
              >
                <Trash2 size={13} />
              </button>
            </div>
          </div>

          {/* Shop Name & ID */}
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: '8px', marginBottom: '4px' }}>
            <h3 style={{ margin: 0, fontSize: '17px', fontWeight: 800, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '6px', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              {shop.username}
              {shop.isVerified && <ShieldCheck size={16} color="#2563EB" />}
            </h3>
            <span style={{ fontSize: '11.5px', fontWeight: 700, color: '#64748B', flexShrink: 0 }}>
              #{String(shop.id).padStart(4, '0')}
            </span>
          </div>

          <p style={{ margin: '0 0 12px 0', fontSize: '12.5px', color: '#64748B', lineHeight: 1.4, minHeight: '34px', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>
            {effectiveBio || 'Manage reels, posts, followers, and opening hours for this merchant.'}
          </p>

          {/* Compact Location & Hours Summary */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '6px', padding: '10px 12px', backgroundColor: '#F8FAFC', borderRadius: '10px', border: '1px solid #E2E8F0', marginBottom: '12px', fontSize: '12px' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '6px', color: '#334155' }}>
              <MapPin size={13} color="#E11D48" style={{ flexShrink: 0 }} />
              <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                {shop.address || shop.location || 'London / Chennai'}
              </span>
            </div>

            <div
              onClick={(e) => {
                e.stopPropagation();
                setShowAllHours(!showAllHours);
              }}
              style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', color: '#334155', cursor: 'pointer' }}
            >
              <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                <Clock size={13} color="#1E3A8A" style={{ flexShrink: 0 }} />
                <span style={{ fontWeight: 700, color: todayItem.isOpen ? '#16A34A' : '#EF4444' }}>
                  {todayItem.isOpen ? 'Open:' : 'Closed:'}
                </span>
                <span style={{ fontWeight: 600, color: '#0F172A' }}>
                  {todayItem.isOpen ? `${todayItem.openTime} - ${todayItem.closeTime}` : 'Closed Today'}
                </span>
              </div>
              <span style={{ fontSize: '10px', color: '#64748B' }}>{showAllHours ? '▲' : '▼'}</span>
            </div>

            {showAllHours && (
              <div
                onClick={(e) => e.stopPropagation()}
                style={{ marginTop: '6px', paddingTop: '6px', borderTop: '1px solid #E2E8F0', display: 'flex', flexDirection: 'column', gap: '3px' }}
              >
                {orderedSchedule.map((d, idx) => (
                  <div key={d.day} style={{ display: 'flex', justifyContent: 'space-between', fontSize: '11.5px', fontWeight: idx === 0 ? 700 : 500, color: idx === 0 ? '#0F172A' : '#64748B' }}>
                    <span>{d.day}</span>
                    <span>{d.isOpen ? `${d.openTime} - ${d.closeTime}` : 'Closed'}</span>
                  </div>
                ))}
              </div>
            )}

            {effectiveWebsite && (
              <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }} onClick={(e) => e.stopPropagation()}>
                <Globe size={13} color="#2563EB" />
                <a
                  href={effectiveWebsite.startsWith('http') ? effectiveWebsite : `https://${effectiveWebsite}`}
                  target="_blank"
                  rel="noreferrer"
                  style={{ color: '#2563EB', fontWeight: 600, textDecoration: 'none', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}
                >
                  {effectiveWebsite}
                </a>
              </div>
            )}
          </div>

          {/* Masked Credentials Bar */}
          <div
            onClick={(e) => e.stopPropagation()}
            style={{
              padding: '8px 12px',
              backgroundColor: '#FFFFFF',
              borderRadius: '10px',
              border: '1px solid #E2E8F0',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: '8px',
              marginBottom: '12px',
              fontSize: '11.5px'
            }}
          >
            <div style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', color: '#475569' }}>
              <strong style={{ color: '#0F172A' }}>Login:</strong>{' '}
              {showCredentials
                ? `${effectiveEmail || 'N/A'} / ${shop.password || '••••'}`
                : (effectiveEmail.includes('@') ? `${effectiveEmail.slice(0, 2)}••••@${effectiveEmail.split('@')[1]}` : '••••••••')}
            </div>
            <button
              type="button"
              onClick={() => setShowCredentials(!showCredentials)}
              style={{
                padding: '3px 8px',
                borderRadius: '6px',
                border: '1px solid #CBD5E1',
                backgroundColor: '#F8FAFC',
                fontSize: '11px',
                fontWeight: 600,
                color: '#334155',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '4px',
                flexShrink: 0
              }}
            >
              {showCredentials ? <EyeOff size={11} /> : <Eye size={11} />}
              {showCredentials ? 'Hide' : 'Show'}
            </button>
          </div>
        </div>

        {/* Footer CTA */}
        <button
          type="button"
          onClick={onSelect}
          className="btn-saas btn-saas-dark btn-saas-rect"
          style={{ width: '100%', padding: '9px 14px', fontSize: '12.5px', justifyContent: 'space-between' }}
        >
          <span>Manage Shop, Reels &amp; Posts</span>
          <ArrowUpRight size={15} />
        </button>
      </div>
    </div>
  );
}

// =========================================================
// MAIN SAAS DASHBOARD SHELL & ALL ADMIN PAGES
// =========================================================
function Dashboard({ token, onLogout }: { token: string; onLogout: () => void }) {
  const [activeTab, setActiveTab] = useState<'dashboard' | 'merchants' | 'deal-templates' | 'menu-items' | 'notifications' | 'settings'>('merchants');
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false);
  const [mobileSidebarOpen, setMobileSidebarOpen] = useState(false);
  const [showProfileMenu, setShowProfileMenu] = useState(false);
  const [globalSearch, setGlobalSearch] = useState('');
  const [showGlobalSearchResults, setShowGlobalSearchResults] = useState(false);
  const searchInputRef = useRef<HTMLInputElement>(null);

  // Toast notifications
  const [toasts, setToasts] = useState<Array<{ id: number; message: string; type: 'success' | 'error' | 'info' }>>([]);
  const showToast = (message: string, type: 'success' | 'error' | 'info' = 'success') => {
    const id = Date.now() + Math.random();
    setToasts((prev) => [...prev, { id, message, type }]);
    setTimeout(() => {
      setToasts((prev) => prev.filter((t) => t.id !== id));
    }, 3500);
  };

  // Core data states
  const [users, setUsers] = useState<any[]>([]);
  const [reels, setReels] = useState<any[]>([]);
  const [dealTemplates, setDealTemplates] = useState<any[]>([]);
  const [menuItems, setMenuItems] = useState<any[]>([]);
  const [loadingData, setLoadingData] = useState(false);

  // Merchant Accounts View state
  const [selectedMerchantId, setSelectedMerchantId] = useState<number | null>(null);
  const [merchantSubView, setMerchantSubView] = useState<'shops' | 'customers'>('shops');
  const [merchantSearch, setMerchantSearch] = useState('');
  const [merchantStatusFilter, setMerchantStatusFilter] = useState<'all' | 'active' | 'suspended' | 'deactivated'>('all');
  const [merchantViewMode, setMerchantViewMode] = useState<'grid' | 'table'>('grid');

  // Delete Shop Modal State (from list)
  const [shopToDelete, setShopToDelete] = useState<any | null>(null);
  const [isDeletingShopFromList, setIsDeletingShopFromList] = useState(false);

  // Add / Edit Shop Modal State
  const [showShopModal, setShowShopModal] = useState(false);
  const [editingShopId, setEditingShopId] = useState<number | null>(null);
  const [shopUsername, setShopUsername] = useState('');
  const [shopEmail, setShopEmail] = useState('');
  const [shopPassword, setShopPassword] = useState('');
  const [shopPhone, setShopPhone] = useState('');
  const [shopBio, setShopBio] = useState('');
  const [shopLocation, setShopLocation] = useState('');
  const [shopAddress, setShopAddress] = useState('');
  const [shopLatitude, setShopLatitude] = useState(51.5074);
  const [shopLongitude, setShopLongitude] = useState(-0.1278);
  const [shopOpeningHours, setShopOpeningHours] = useState('Mon - Sun: 10:00 AM - 10:00 PM');
  const [shopCategory, setShopCategory] = useState('Chicken Burger');
  const [shopWebsite, setShopWebsite] = useState('');
  const [shopCoverImage, setShopCoverImage] = useState('');
  const [shopPhoto, setShopPhoto] = useState('');
  const [shopStatus, setShopStatus] = useState('active');
  const [shopStatusReason, setShopStatusReason] = useState('');
  const [isUploadingShopCover, setIsUploadingShopCover] = useState(false);
  const [isUploadingShopAvatar, setIsUploadingShopAvatar] = useState(false);
  const shopCoverInputRef = useRef<HTMLInputElement>(null);
  const shopAvatarInputRef = useRef<HTMLInputElement>(null);

  // Map Picker Modal State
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

  // Deal Templates State
  const [selectedTemplateCategory, setSelectedTemplateCategory] = useState('All Categories');
  const [showTemplateModal, setShowTemplateModal] = useState(false);
  const [tplTitle, setTplTitle] = useState('');
  const [tplSubtitle, setTplSubtitle] = useState('');
  const [tplPrice, setTplPrice] = useState('');
  const [tplCategory, setTplCategory] = useState('Burgers & Fast Food');
  const [tplImageUrl, setTplImageUrl] = useState('');

  // Menu Items State
  const [menuSearchQuery, setMenuSearchQuery] = useState('');
  const [selectedMenuCategory, setSelectedMenuCategory] = useState('All');
  const [showMenuModal, setShowMenuModal] = useState(false);
  const [menuName, setMenuName] = useState('');
  const [menuCategory, setMenuCategory] = useState('Burgers');
  const [menuPrice, setMenuPrice] = useState('');
  const [menuDescription, setMenuDescription] = useState('');
  const [menuImageUrl, setMenuImageUrl] = useState('');
  const [menuShopName, setMenuShopName] = useState('All Shops');
  const [menuIsAvailable, setMenuIsAvailable] = useState(true);

  // Notifications State
  const [readNotifIds, setReadNotifIds] = useState<string[]>([]);
  const [notifFilter, setNotifFilter] = useState<'all' | 'unread'>('all');

  // Ctrl+K Global Search Shortcut
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        searchInputRef.current?.focus();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  useEffect(() => {
    fetchData();
  }, [activeTab]);

  const fetchData = async () => {
    setLoadingData(true);
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const [usersRes, reelsRes, tplRes, menuRes] = await Promise.allSettled([
        axios.get(`${API_BASE}/admin/users`, config),
        axios.get(`${API_BASE}/reels`, config),
        axios.get(`${API_BASE}/deals/templates`, config),
        axios.get(`${API_BASE}/menu/items`, config),
      ]);

      if (usersRes.status === 'fulfilled' && Array.isArray(usersRes.value.data)) {
        setUsers(usersRes.value.data);
      }
      if (reelsRes.status === 'fulfilled') {
        const rData = reelsRes.value.data;
        if (Array.isArray(rData)) setReels(rData);
        else if (Array.isArray(rData?.reels)) setReels(rData.reels);
      }
      if (tplRes.status === 'fulfilled' && tplRes.value.data) {
        const td = tplRes.value.data;
        if (Array.isArray(td)) {
          setDealTemplates(td);
        } else if (typeof td === 'object') {
          const flat: any[] = [];
          Object.keys(td).forEach((cat) => {
            if (Array.isArray(td[cat])) {
              td[cat].forEach((item: any) => flat.push({ ...item, category: item.category || cat, subtitle: item.subtitle || item.description || item.get || '' }));
            }
          });
          setDealTemplates(flat);
        }
      }
      if (menuRes.status === 'fulfilled' && Array.isArray(menuRes.value.data)) {
        setMenuItems(menuRes.value.data);
      }
    } catch (err) {
      console.error('Failed to fetch dashboard data:', err);
    } finally {
      setLoadingData(false);
    }
  };

  // Upload File Helper for Add/Edit Shop Modal
  const handleShopModalFileUpload = async (file: File, target: 'cover' | 'avatar') => {
    if (target === 'cover') setIsUploadingShopCover(true);
    else setIsUploadingShopAvatar(true);

    try {
      const reader = new FileReader();
      reader.onload = async () => {
        try {
          const base64Data = reader.result as string;
          const config = { headers: { Authorization: `Bearer ${token}` } };
          const res = await axios.post(`${API_BASE}/admin/upload`, {
            base64Data,
            fileName: file.name,
            mimeType: file.type
          }, config);
          if (target === 'cover') setShopCoverImage(res.data.url);
          else setShopPhoto(res.data.url);
          showToast('Image uploaded successfully!', 'success');
        } catch (err: any) {
          showToast(err.response?.data?.error || 'Failed to upload image', 'error');
        } finally {
          setIsUploadingShopCover(false);
          setIsUploadingShopAvatar(false);
        }
      };
      reader.readAsDataURL(file);
    } catch (_) {
      setIsUploadingShopCover(false);
      setIsUploadingShopAvatar(false);
    }
  };

  // Geocoding helpers for Map Modal
  const handleSearchInputChange = async (val: string) => {
    setMapSearchQuery(val);
    if (val.trim().length >= 2) {
      setShowSuggestions(true);
      try {
        const res = await fetch(`https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(val)}&format=json&addressdetails=1&limit=5`);
        if (res.ok) {
          const data = await res.json();
          if (Array.isArray(data)) {
            setSuggestions(data.map((item: any) => {
              const parts = (item.display_name || '').split(',');
              return {
                name: parts[0]?.trim() || val,
                address: parts.slice(1, 4).join(',').trim() || item.display_name,
                lat: parseFloat(item.lat),
                lng: parseFloat(item.lon),
                tag: item.type ? item.type.toUpperCase() : 'LOCATION'
              };
            }));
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
      const res = await fetch(`https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(query)}&format=json&addressdetails=1&limit=5`);
      if (res.ok) {
        const data = await res.json();
        if (Array.isArray(data) && data.length > 0) {
          const parsed = data.map((item: any) => {
            const parts = (item.display_name || '').split(',');
            return {
              name: parts[0]?.trim() || query,
              address: parts.slice(1, 4).join(',').trim() || item.display_name,
              lat: parseFloat(item.lat),
              lng: parseFloat(item.lon),
              tag: item.type ? item.type.toUpperCase() : 'LOCATION'
            };
          });
          setSearchResults(parsed);
          setShopLocation(parsed[0].name);
          setShopAddress(parsed[0].address);
          setShopLatitude(parsed[0].lat);
          setShopLongitude(parsed[0].lng);
          setIsGeocoding(false);
          return;
        }
      }
    } catch (_) {}
    setShopLocation(query.trim());
    setShopAddress(`${query.trim()}, Verified Location`);
    setIsGeocoding(false);
  };

  // Delete User / Customer
  const deleteUser = async (id: number) => {
    if (!window.confirm('Are you sure you want to delete this user account?')) return;
    try {
      await axios.delete(`${API_BASE}/admin/users/${id}`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setUsers(users.filter((u) => u.id !== id));
      showToast('User account deleted.', 'success');
    } catch (_) {
      showToast('Failed to delete user.', 'error');
    }
  };

  // Delete Shop from List
  const handleConfirmDeleteShopFromList = async () => {
    if (!shopToDelete) return;
    try {
      setIsDeletingShopFromList(true);
      await axios.delete(`${API_BASE}/admin/merchants/${shopToDelete.id}`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setUsers((prev) => prev.filter((u) => u.id !== shopToDelete.id));
      showToast(`Shop "${shopToDelete.username}" deleted successfully.`, 'success');
      setShopToDelete(null);
    } catch (err: any) {
      showToast(err.response?.data?.error || 'Failed to delete shop', 'error');
    } finally {
      setIsDeletingShopFromList(false);
    }
  };

  // Open Create Shop Modal
  const openCreateShopModal = () => {
    setEditingShopId(null);
    setShopUsername('');
    setShopEmail('');
    setShopPassword('');
    setShopPhone('');
    setShopBio('');
    setShopLocation('');
    setShopAddress('');
    setShopLatitude(51.5074);
    setShopLongitude(-0.1278);
    setShopOpeningHours('Mon - Sun: 10:00 AM - 10:00 PM');
    setShopCategory('Chicken Burger');
    setShopWebsite('');
    setShopCoverImage('');
    setShopPhoto('');
    setShopStatus('active');
    setShopStatusReason('');
    setShowShopModal(true);
  };

  // Open Edit Shop Modal
  const openEditShopModal = (shop: any) => {
    const pb = parseBioMetadata(shop.bio || '');
    setEditingShopId(shop.id);
    setShopUsername(shop.username || '');
    setShopEmail(shop.email || pb.email || '');
    setShopPassword('');
    setShopPhone(shop.phoneNumber || '');
    setShopBio(pb.bio || shop.bio || '');
    setShopLocation(shop.location || '');
    setShopAddress(shop.address || '');
    setShopLatitude(shop.latitude ? Number(shop.latitude) : 51.5074);
    setShopLongitude(shop.longitude ? Number(shop.longitude) : -0.1278);
    setShopOpeningHours(shop.openingHours || 'Mon - Sun: 10:00 AM - 10:00 PM');
    setShopCategory(shop.category || pb.category || 'Restaurant & Cafe');
    setShopWebsite(shop.website || pb.website || '');
    setShopCoverImage(shop.coverImage || shop.cover || pb.coverImage || '');
    setShopPhoto(shop.userPhoto || '');
    setShopStatus(shop.status || 'active');
    setShopStatusReason(shop.statusReason || '');
    setShowShopModal(true);
  };

  const handleSaveShop = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const payload: any = {
        username: shopUsername,
        email: shopEmail,
        phoneNumber: shopPhone,
        bio: shopBio,
        location: shopLocation,
        address: shopAddress,
        latitude: shopLatitude,
        longitude: shopLongitude,
        openingHours: shopOpeningHours,
        category: shopCategory,
        website: shopWebsite,
        coverImage: shopCoverImage,
        userPhoto: shopPhoto,
        status: shopStatus,
        reason: shopStatus !== 'active' ? shopStatusReason.trim() : null,
        role: 'shop'
      };
      if (shopPassword.trim()) payload.password = shopPassword.trim();

      if (editingShopId) {
        await axios.put(`${API_BASE}/admin/merchants/${editingShopId}`, payload, config);
        showToast('Shop profile updated successfully!', 'success');
      } else {
        await axios.post(`${API_BASE}/admin/create-shopowner`, payload, config);
        showToast('New merchant shop created!', 'success');
      }
      setShowShopModal(false);
      fetchData();
    } catch (err: any) {
      showToast(err.response?.data?.message || err.response?.data?.error || 'Failed to save shop', 'error');
    }
  };

  // Deal Template Handlers
  const handleAddTemplate = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const payload = {
        title: tplTitle,
        subtitle: tplSubtitle,
        description: tplSubtitle,
        price: tplPrice,
        category: tplCategory,
        imageUrl: tplImageUrl || 'https://images.unsplash.com/photo-1550547660-d9450f859349?w=500'
      };
      const res = await axios.post(`${API_BASE}/deals/templates`, payload, config);
      setDealTemplates([{ id: res.data?.id || Date.now(), ...payload }, ...dealTemplates]);
      setShowTemplateModal(false);
      setTplTitle('');
      setTplSubtitle('');
      setTplPrice('');
      setTplImageUrl('');
      showToast('Deal template created!', 'success');
    } catch (_) {
      showToast('Failed to create deal template', 'error');
    }
  };

  const deleteTemplate = async (id: number) => {
    if (!window.confirm('Delete this deal template?')) return;
    try {
      await axios.delete(`${API_BASE}/deals/templates/${id}`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setDealTemplates(dealTemplates.filter((t) => t.id !== id));
      showToast('Deal template deleted.', 'success');
    } catch (_) {
      showToast('Failed to delete template', 'error');
    }
  };

  // Menu Item Handlers
  const handleAddMenuItem = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const payload = {
        name: menuName,
        category: menuCategory,
        price: menuPrice,
        description: menuDescription,
        imageUrl: menuImageUrl || 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500',
        shopName: menuShopName,
        isAvailable: menuIsAvailable
      };
      const res = await axios.post(`${API_BASE}/menu/items`, payload, config);
      setMenuItems([{ id: res.data?.id || Date.now(), ...payload }, ...menuItems]);
      setShowMenuModal(false);
      setMenuName('');
      setMenuPrice('');
      setMenuDescription('');
      setMenuImageUrl('');
      showToast('Menu item added!', 'success');
    } catch (_) {
      showToast('Failed to add menu item', 'error');
    }
  };

  const deleteMenuItem = async (id: number) => {
    if (!window.confirm('Delete this menu item?')) return;
    try {
      await axios.delete(`${API_BASE}/menu/items/${id}`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setMenuItems(menuItems.filter((m) => m.id !== id));
      showToast('Menu item removed.', 'success');
    } catch (_) {
      showToast('Failed to delete menu item', 'error');
    }
  };

  // Computed Platform Statistics
  const shopUsers = users.filter((u) => u.role === 'shopowner' || u.role === 'shop');
  const regularUsers = users.filter((u) => u.role !== 'shopowner' && u.role !== 'shop' && u.role !== 'admin');
  const activeMerchantsCount = shopUsers.filter((s) => (s.status || 'active').toLowerCase() === 'active').length;
  const suspendedOrDeactivatedCount = shopUsers.filter((s) => (s.status || 'active').toLowerCase() !== 'active').length;

  const totalReelsCount = reels.filter((r) => (r.type || 'REEL').toUpperCase() === 'REEL').length || reels.length;
  const totalPostsCount = reels.filter((r) => (r.type || '').toUpperCase() === 'POST').length;
  const totalFollowersCount = regularUsers.length;
  const unpublishedContentCount = reels.filter((r) => r.adminPublished === false || r.status === 'unpublished_by_admin' || r.status === 'unpublished').length;
  const pendingModerationCount = suspendedOrDeactivatedCount + unpublishedContentCount;

  // Filtered Merchant Shops
  const filteredShops = shopUsers.filter((s) => {
    const q = merchantSearch.toLowerCase().trim();
    const matchesSearch = !q ||
      (s.username || '').toLowerCase().includes(q) ||
      (s.email || '').toLowerCase().includes(q) ||
      (s.category || '').toLowerCase().includes(q) ||
      (s.location || '').toLowerCase().includes(q) ||
      String(s.id).includes(q);
    const statusNorm = (s.status || 'active').toLowerCase();
    const matchesStatus = merchantStatusFilter === 'all' || statusNorm === merchantStatusFilter;
    return matchesSearch && matchesStatus;
  });

  // Dynamic Notifications List built from real platform data
  const platformNotifications = [
    ...shopUsers.slice(0, 4).map((s) => ({
      id: `shop-${s.id}`,
      title: `Merchant Active: ${s.username}`,
      desc: `Shop account #${String(s.id).padStart(4, '0')} (${s.category || 'Restaurant'}) is registered on B/alt.`,
      time: s.created_at ? new Date(s.created_at).toLocaleDateString('en-GB') : 'Recent',
      type: (s.status || 'active') === 'active' ? 'shop' : 'alert',
      shopId: s.id
    })),
    ...reels.slice(0, 3).map((r) => ({
      id: `reel-${r.id}`,
      title: `New ${r.type === 'POST' ? 'Post' : 'Reel'} Published (#${r.id})`,
      desc: r.caption ? r.caption.slice(0, 70) : 'Media content uploaded to platform feed.',
      time: r.created_at ? new Date(r.created_at).toLocaleDateString('en-GB') : 'Recent',
      type: 'content',
      shopId: r.user_id || r.userId
    }))
  ];
  const unreadNotificationsCount = Math.max(0, platformNotifications.filter((n) => !readNotifIds.includes(n.id)).length);

  // Global search results
  const globalSearchMatchedShops = globalSearch.trim()
    ? shopUsers.filter((s) =>
        (s.username || '').toLowerCase().includes(globalSearch.toLowerCase()) ||
        (s.category || '').toLowerCase().includes(globalSearch.toLowerCase()) ||
        String(s.id).includes(globalSearch)
      ).slice(0, 5)
    : [];

  return (
    <div className="saas-shell" onClick={() => { setShowProfileMenu(false); setShowGlobalSearchResults(false); }}>
      {/* =========================================================
          1. DARK NAVY COLLAPSIBLE SIDEBAR
          ========================================================= */}
      <aside className={`saas-sidebar ${sidebarCollapsed ? 'collapsed' : ''} ${mobileSidebarOpen ? 'mobile-open' : ''}`}>
        {/* Brand Header */}
        <div className="saas-sidebar-brand">
          <div style={{ display: 'flex', alignItems: 'center', gap: '12px', overflow: 'hidden' }}>
            <div className="saas-brand-logo">
              <Play size={18} fill="white" color="white" style={{ marginLeft: '2px' }} />
            </div>
            {!sidebarCollapsed && (
              <div style={{ overflow: 'hidden' }}>
                <div style={{ fontSize: '16.5px', fontWeight: 800, color: '#FFFFFF', letterSpacing: '-0.02em', whiteSpace: 'nowrap' }}>
                  Reels Admin
                </div>
                <div style={{ fontSize: '10.5px', color: '#94A3B8', fontWeight: 500, whiteSpace: 'nowrap' }}>
                  Manage • Moderate • Grow
                </div>
              </div>
            )}
          </div>

          <button
            type="button"
            onClick={() => setSidebarCollapsed(!sidebarCollapsed)}
            style={{
              width: '26px',
              height: '26px',
              borderRadius: '7px',
              border: '1px solid rgba(255,255,255,0.1)',
              backgroundColor: 'rgba(255,255,255,0.04)',
              color: '#94A3B8',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              flexShrink: 0
            }}
            title={sidebarCollapsed ? 'Expand Sidebar' : 'Collapse Sidebar'}
          >
            {sidebarCollapsed ? <ChevronRight size={14} /> : <ChevronLeft size={14} />}
          </button>
        </div>

        {/* Navigation Links */}
        <nav className="saas-nav-list">
          <button
            className={`saas-nav-item ${activeTab === 'dashboard' && !selectedMerchantId ? 'active' : ''}`}
            onClick={() => {
              setSelectedMerchantId(null);
              setActiveTab('dashboard');
              setMobileSidebarOpen(false);
            }}
            title="Dashboard"
          >
            <LayoutDashboard size={18} style={{ flexShrink: 0 }} />
            {!sidebarCollapsed && <span>Dashboard</span>}
          </button>

          <button
            className={`saas-nav-item ${(activeTab === 'merchants' || selectedMerchantId !== null) ? 'active' : ''}`}
            onClick={() => {
              setSelectedMerchantId(null);
              setActiveTab('merchants');
              setMobileSidebarOpen(false);
            }}
            title="Merchant Accounts"
          >
            <Store size={18} style={{ flexShrink: 0 }} />
            {!sidebarCollapsed && <span>Merchant Accounts</span>}
          </button>

          <button
            className={`saas-nav-item ${activeTab === 'deal-templates' && !selectedMerchantId ? 'active' : ''}`}
            onClick={() => {
              setSelectedMerchantId(null);
              setActiveTab('deal-templates');
              setMobileSidebarOpen(false);
            }}
            title="Deal Templates"
          >
            <Tag size={18} style={{ flexShrink: 0 }} />
            {!sidebarCollapsed && <span>Deal Templates</span>}
          </button>

          <button
            className={`saas-nav-item ${activeTab === 'menu-items' && !selectedMerchantId ? 'active' : ''}`}
            onClick={() => {
              setSelectedMerchantId(null);
              setActiveTab('menu-items');
              setMobileSidebarOpen(false);
            }}
            title="Shop Menu Items"
          >
            <Utensils size={18} style={{ flexShrink: 0 }} />
            {!sidebarCollapsed && <span>Shop Menu Items</span>}
          </button>

          <div className="saas-nav-divider" />

          <button
            className={`saas-nav-item ${activeTab === 'notifications' && !selectedMerchantId ? 'active' : ''}`}
            onClick={() => {
              setSelectedMerchantId(null);
              setActiveTab('notifications');
              setMobileSidebarOpen(false);
            }}
            title="Notifications"
          >
            <Bell size={18} style={{ flexShrink: 0 }} />
            {!sidebarCollapsed && <span>Notifications</span>}
            {!sidebarCollapsed && unreadNotificationsCount > 0 && (
              <span className="saas-nav-badge">{unreadNotificationsCount}</span>
            )}
          </button>

          <button
            className={`saas-nav-item ${activeTab === 'settings' && !selectedMerchantId ? 'active' : ''}`}
            onClick={() => {
              setSelectedMerchantId(null);
              setActiveTab('settings');
              setMobileSidebarOpen(false);
            }}
            title="Settings"
          >
            <SettingsIcon size={18} style={{ flexShrink: 0 }} />
            {!sidebarCollapsed && <span>Settings</span>}
          </button>
        </nav>

        {/* Bottom Admin Profile & Logout */}
        <div className="saas-sidebar-footer">
          <div style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: sidebarCollapsed ? 'center' : 'space-between',
            padding: '10px 10px',
            borderRadius: '12px',
            backgroundColor: 'rgba(255, 255, 255, 0.04)',
            border: '1px solid rgba(255, 255, 255, 0.06)'
          }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '10px', overflow: 'hidden' }}>
              <div style={{
                width: '34px',
                height: '34px',
                borderRadius: '50%',
                background: 'linear-gradient(135deg, #E2E8F0 0%, #CBD5E1 100%)',
                color: '#0F172A',
                fontWeight: 800,
                fontSize: '13px',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                flexShrink: 0
              }}>
                A
              </div>
              {!sidebarCollapsed && (
                <div style={{ overflow: 'hidden' }}>
                  <div style={{ fontSize: '13px', fontWeight: 700, color: '#FFFFFF', whiteSpace: 'nowrap' }}>Admin</div>
                  <div style={{ fontSize: '11px', color: '#94A3B8', whiteSpace: 'nowrap' }}>Super Admin</div>
                </div>
              )}
            </div>

            {!sidebarCollapsed && (
              <button
                type="button"
                onClick={onLogout}
                title="Sign Out"
                style={{
                  background: 'none',
                  border: 'none',
                  color: '#94A3B8',
                  padding: '6px',
                  borderRadius: '8px',
                  display: 'flex',
                  alignItems: 'center'
                }}
              >
                <LogOut size={16} />
              </button>
            )}
          </div>
        </div>
      </aside>

      {/* =========================================================
          2. MAIN WORKSPACE (STICKY HEADER + CONTENT)
          ========================================================= */}
      <div className={`saas-main ${sidebarCollapsed ? 'sidebar-collapsed' : ''}`}>
        {/* Sticky Top Header Bar */}
        <header className="saas-topbar">
          <div style={{ display: 'flex', alignItems: 'center', gap: '12px', flex: 1 }}>
            {/* Mobile Hamburger Button */}
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                setMobileSidebarOpen(!mobileSidebarOpen);
              }}
              style={{
                display: window.innerWidth <= 1024 ? 'inline-flex' : 'none',
                width: '36px',
                height: '36px',
                borderRadius: '8px',
                border: '1px solid #E2E8F0',
                backgroundColor: '#FFFFFF',
                alignItems: 'center',
                justifyContent: 'center',
                color: '#334155'
              }}
            >
              <Menu size={18} />
            </button>

            {/* Global Search Box */}
            <div className="saas-search-box" onClick={(e) => e.stopPropagation()}>
              <Search size={15} color="#94A3B8" style={{ position: 'absolute', left: '14px', pointerEvents: 'none' }} />
              <input
                ref={searchInputRef}
                type="text"
                className="saas-search-input"
                placeholder="Search shops, reels, posts..."
                value={globalSearch}
                onFocus={() => setShowGlobalSearchResults(true)}
                onChange={(e) => {
                  setGlobalSearch(e.target.value);
                  setShowGlobalSearchResults(true);
                }}
              />
              <span className="saas-kbd">Ctrl + K</span>

              {/* Quick Global Search Dropdown */}
              {showGlobalSearchResults && globalSearch.trim().length > 0 && (
                <div style={{
                  position: 'absolute',
                  top: '46px',
                  left: 0,
                  right: 0,
                  backgroundColor: '#FFFFFF',
                  borderRadius: '14px',
                  border: '1px solid #E2E8F0',
                  boxShadow: '0 16px 32px rgba(15, 23, 42, 0.14)',
                  padding: '8px',
                  zIndex: 100
                }}>
                  <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', padding: '6px 10px', textTransform: 'uppercase' }}>
                    Merchant Shops ({globalSearchMatchedShops.length})
                  </div>
                  {globalSearchMatchedShops.length === 0 ? (
                    <div style={{ padding: '12px 10px', fontSize: '13px', color: '#64748B' }}>
                      No matching shops found for "{globalSearch}"
                    </div>
                  ) : (
                    globalSearchMatchedShops.map((shop) => (
                      <div
                        key={shop.id}
                        onClick={() => {
                          setSelectedMerchantId(shop.id);
                          setActiveTab('merchants');
                          setShowGlobalSearchResults(false);
                          setGlobalSearch('');
                        }}
                        style={{
                          display: 'flex',
                          alignItems: 'center',
                          justifyContent: 'space-between',
                          padding: '8px 10px',
                          borderRadius: '10px',
                          cursor: 'pointer'
                        }}
                      >
                        <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                          <img
                            src={shop.userPhoto || DEFAULT_PLACEHOLDER}
                            alt=""
                            onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                            style={{ width: '30px', height: '30px', borderRadius: '50%', objectFit: 'cover' }}
                          />
                          <div>
                            <div style={{ fontSize: '13px', fontWeight: 700, color: '#0F172A' }}>{shop.username}</div>
                            <div style={{ fontSize: '11px', color: '#64748B' }}>{shop.category || 'Restaurant'} • #{String(shop.id).padStart(4, '0')}</div>
                          </div>
                        </div>
                        <ArrowUpRight size={14} color="#64748B" />
                      </div>
                    ))
                  )}
                </div>
              )}
            </div>
          </div>

          {/* Right Header Controls: Notification Bell + Admin Profile Menu */}
          <div style={{ display: 'flex', alignItems: 'center', gap: '16px' }}>
            {/* Notification Bell */}
            <button
              type="button"
              onClick={() => {
                setSelectedMerchantId(null);
                setActiveTab('notifications');
              }}
              style={{
                position: 'relative',
                width: '38px',
                height: '38px',
                borderRadius: '50%',
                border: '1px solid #E2E8F0',
                backgroundColor: '#FFFFFF',
                color: '#334155',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center'
              }}
              title="Notifications"
            >
              <Bell size={17} />
              {unreadNotificationsCount > 0 && (
                <span style={{
                  position: 'absolute',
                  top: '-3px',
                  right: '-3px',
                  backgroundColor: '#EF4444',
                  color: '#FFFFFF',
                  fontSize: '10px',
                  fontWeight: 800,
                  width: '18px',
                  height: '18px',
                  borderRadius: '50%',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  border: '2px solid #FFFFFF'
                }}>
                  {unreadNotificationsCount}
                </span>
              )}
            </button>

            {/* Admin Profile Dropdown Trigger */}
            <div style={{ position: 'relative' }} onClick={(e) => e.stopPropagation()}>
              <button
                type="button"
                onClick={() => setShowProfileMenu(!showProfileMenu)}
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '10px',
                  background: 'transparent',
                  border: 'none',
                  padding: '4px 6px',
                  borderRadius: '999px'
                }}
              >
                <div style={{
                  width: '36px',
                  height: '36px',
                  borderRadius: '50%',
                  backgroundColor: '#0F172A',
                  color: '#FFFFFF',
                  fontWeight: 700,
                  fontSize: '14px',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center'
                }}>
                  A
                </div>
                <div style={{ textAlign: 'left', lineHeight: 1.25 }}>
                  <div style={{ fontSize: '13px', fontWeight: 700, color: '#0F172A' }}>Admin</div>
                  <div style={{ fontSize: '11px', color: '#64748B' }}>Super Admin</div>
                </div>
                <ChevronDown size={14} color="#64748B" />
              </button>

              {showProfileMenu && (
                <div style={{
                  position: 'absolute',
                  top: '48px',
                  right: 0,
                  width: '200px',
                  backgroundColor: '#FFFFFF',
                  borderRadius: '14px',
                  border: '1px solid #E2E8F0',
                  boxShadow: '0 14px 28px rgba(15, 23, 42, 0.14)',
                  padding: '6px',
                  zIndex: 100
                }}>
                  <button
                    onClick={() => {
                      setShowProfileMenu(false);
                      setSelectedMerchantId(null);
                      setActiveTab('dashboard');
                    }}
                    style={{ width: '100%', padding: '9px 12px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '13px', fontWeight: 600, color: '#1E293B', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                  >
                    <LayoutDashboard size={15} color="#64748B" /> Dashboard Overview
                  </button>
                  <button
                    onClick={() => {
                      setShowProfileMenu(false);
                      setSelectedMerchantId(null);
                      setActiveTab('settings');
                    }}
                    style={{ width: '100%', padding: '9px 12px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '13px', fontWeight: 600, color: '#1E293B', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                  >
                    <SettingsIcon size={15} color="#64748B" /> Platform Settings
                  </button>
                  <div style={{ height: '1px', backgroundColor: '#F1F5F9', margin: '4px 0' }} />
                  <button
                    onClick={onLogout}
                    style={{ width: '100%', padding: '9px 12px', border: 'none', background: 'transparent', borderRadius: '8px', fontSize: '13px', fontWeight: 600, color: '#E11D48', display: 'flex', alignItems: 'center', gap: '8px', textAlign: 'left' }}
                  >
                    <LogOut size={15} /> Sign Out
                  </button>
                </div>
              )}
            </div>
          </div>
        </header>

        {/* Main Content Workspace */}
        <main className="saas-content">
          {/* =========================================================
              MERCHANT / SHOP DETAILS VIEW (WHEN A SHOP IS SELECTED)
              ========================================================= */}
          {selectedMerchantId !== null ? (
            <MerchantDetailsView
              merchantId={selectedMerchantId}
              token={token}
              onBack={() => {
                setSelectedMerchantId(null);
                fetchData();
              }}
              onUpdated={() => fetchData()}
            />
          ) : (
            <>
              {/* =========================================================
                  PAGE 1: DASHBOARD OVERVIEW (6 KPI CARDS + ACTIVITY)
                  ========================================================= */}
              {activeTab === 'dashboard' && (
                <div className="fade-in">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '22px', gap: '16px', flexWrap: 'wrap' }}>
                    <div>
                      <h1 style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
                        Dashboard Overview
                      </h1>
                      <p style={{ fontSize: '13.5px', color: '#64748B', margin: 0 }}>
                        Real-time statistics across B/alt merchant shops, short reels, posts, followers, and content moderation
                      </p>
                    </div>
                    <div style={{ display: 'flex', gap: '10px' }}>
                      <button
                        onClick={fetchData}
                        className="btn-saas btn-saas-secondary"
                      >
                        <RefreshCw size={14} className={loadingData ? 'animate-spin' : ''} /> Refresh
                      </button>
                      <button
                        onClick={openCreateShopModal}
                        className="btn-saas btn-saas-primary"
                      >
                        <Plus size={15} /> Add New Shop
                      </button>
                    </div>
                  </div>

                  {/* 6 Key Statistics Cards */}
                  <div className="dashboard-kpi-grid">
                    {/* 1. Total Merchants */}
                    <div
                      onClick={() => { setActiveTab('merchants'); setMerchantSubView('shops'); setMerchantStatusFilter('all'); }}
                      className="saas-card saas-card-hover"
                      style={{ padding: '20px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                        <div style={{ width: '48px', height: '48px', borderRadius: '14px', backgroundColor: '#EFF6FF', color: '#2563EB', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                          <Store size={22} />
                        </div>
                        <div>
                          <div style={{ fontSize: '12.5px', fontWeight: 600, color: '#64748B', marginBottom: '4px' }}>Total Merchants</div>
                          <div style={{ fontSize: '28px', fontWeight: 800, color: '#0F172A', lineHeight: 1 }}>{shopUsers.length}</div>
                        </div>
                      </div>
                      <span className="status-pill active">Registered</span>
                    </div>

                    {/* 2. Active Merchants */}
                    <div
                      onClick={() => { setActiveTab('merchants'); setMerchantSubView('shops'); setMerchantStatusFilter('active'); }}
                      className="saas-card saas-card-hover"
                      style={{ padding: '20px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                        <div style={{ width: '48px', height: '48px', borderRadius: '14px', backgroundColor: '#DCFCE7', color: '#16A34A', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                          <ShieldCheck size={22} />
                        </div>
                        <div>
                          <div style={{ fontSize: '12.5px', fontWeight: 600, color: '#64748B', marginBottom: '4px' }}>Active Merchants</div>
                          <div style={{ fontSize: '28px', fontWeight: 800, color: '#0F172A', lineHeight: 1 }}>{activeMerchantsCount}</div>
                        </div>
                      </div>
                      <span className="status-pill active">
                        {shopUsers.length > 0 ? `${Math.round((activeMerchantsCount / shopUsers.length) * 100)}% Live` : '100% Live'}
                      </span>
                    </div>

                    {/* 3. Total Reels */}
                    <div
                      onClick={() => setActiveTab('merchants')}
                      className="saas-card saas-card-hover"
                      style={{ padding: '20px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                        <div style={{ width: '48px', height: '48px', borderRadius: '14px', backgroundColor: '#FFE4E6', color: '#F43F5E', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                          <Video size={22} />
                        </div>
                        <div>
                          <div style={{ fontSize: '12.5px', fontWeight: 600, color: '#64748B', marginBottom: '4px' }}>Total Reels</div>
                          <div style={{ fontSize: '28px', fontWeight: 800, color: '#0F172A', lineHeight: 1 }}>{totalReelsCount}</div>
                        </div>
                      </div>
                      <span style={{ fontSize: '12px', fontWeight: 700, color: '#16A34A' }}>↑ Short Videos</span>
                    </div>

                    {/* 4. Total Posts */}
                    <div
                      onClick={() => setActiveTab('merchants')}
                      className="saas-card saas-card-hover"
                      style={{ padding: '20px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                        <div style={{ width: '48px', height: '48px', borderRadius: '14px', backgroundColor: '#D1FAE5', color: '#10B981', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                          <ImageIcon size={22} />
                        </div>
                        <div>
                          <div style={{ fontSize: '12.5px', fontWeight: 600, color: '#64748B', marginBottom: '4px' }}>Total Posts</div>
                          <div style={{ fontSize: '28px', fontWeight: 800, color: '#0F172A', lineHeight: 1 }}>{totalPostsCount}</div>
                        </div>
                      </div>
                      <span style={{ fontSize: '12px', fontWeight: 700, color: '#059669' }}>Photo Deals</span>
                    </div>

                    {/* 5. Total Followers / Users */}
                    <div
                      onClick={() => { setActiveTab('merchants'); setMerchantSubView('customers'); }}
                      className="saas-card saas-card-hover"
                      style={{ padding: '20px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                        <div style={{ width: '48px', height: '48px', borderRadius: '14px', backgroundColor: '#F3E8FF', color: '#8B5CF6', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                          <Users size={22} />
                        </div>
                        <div>
                          <div style={{ fontSize: '12.5px', fontWeight: 600, color: '#64748B', marginBottom: '4px' }}>Total Followers &amp; Users</div>
                          <div style={{ fontSize: '28px', fontWeight: 800, color: '#0F172A', lineHeight: 1 }}>{totalFollowersCount}</div>
                        </div>
                      </div>
                      <span style={{ fontSize: '12px', fontWeight: 700, color: '#8B5CF6' }}>Mobile App</span>
                    </div>

                    {/* 6. Pending Moderation */}
                    <div
                      onClick={() => { setActiveTab('merchants'); setMerchantSubView('shops'); }}
                      className="saas-card saas-card-hover"
                      style={{ padding: '20px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                        <div style={{ width: '48px', height: '48px', borderRadius: '14px', backgroundColor: '#FEF3C7', color: '#D97706', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                          <AlertCircle size={22} />
                        </div>
                        <div>
                          <div style={{ fontSize: '12.5px', fontWeight: 600, color: '#64748B', marginBottom: '4px' }}>Pending Moderation</div>
                          <div style={{ fontSize: '28px', fontWeight: 800, color: '#0F172A', lineHeight: 1 }}>{pendingModerationCount}</div>
                        </div>
                      </div>
                      <span className={`status-pill ${pendingModerationCount > 0 ? 'suspended' : 'active'}`}>
                        {pendingModerationCount > 0 ? 'Needs Review' : 'All Clear'}
                      </span>
                    </div>
                  </div>

                  {/* Merchant Activity & Quick Actions Split */}
                  <div style={{ display: 'grid', gridTemplateColumns: 'minmax(0, 2fr) minmax(300px, 1fr)', gap: '20px' }}>
                    {/* Left: Merchant Shops Directory Table */}
                    <div className="saas-card" style={{ overflow: 'hidden' }}>
                      <div style={{ padding: '18px 22px', borderBottom: '1px solid #E2E8F0', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                        <div>
                          <h3 style={{ margin: 0, fontSize: '16px', fontWeight: 800, color: '#0F172A' }}>Recent Merchant Accounts</h3>
                          <p style={{ margin: '2px 0 0 0', fontSize: '12px', color: '#64748B' }}>Click any shop to manage its reels, posts, opening hours, and moderation</p>
                        </div>
                        <button
                          onClick={() => setActiveTab('merchants')}
                          className="btn-saas btn-saas-secondary"
                          style={{ fontSize: '12px', padding: '6px 12px' }}
                        >
                          View All ({shopUsers.length})
                        </button>
                      </div>

                      <div style={{ overflowX: 'auto' }}>
                        <table className="saas-table">
                          <thead>
                            <tr>
                              <th>Shop Profile</th>
                              <th>Category</th>
                              <th>Location</th>
                              <th>Status</th>
                              <th style={{ textAlign: 'right' }}>Action</th>
                            </tr>
                          </thead>
                          <tbody>
                            {shopUsers.slice(0, 6).map((shop) => {
                              const pb = parseBioMetadata(shop.bio || '');
                              const cat = shop.category || pb.category || 'Restaurant';
                              const statusNorm = (shop.status || 'active').toLowerCase();
                              return (
                                <tr key={shop.id} onClick={() => setSelectedMerchantId(shop.id)} style={{ cursor: 'pointer' }}>
                                  <td>
                                    <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                                      <img
                                        src={shop.userPhoto || DEFAULT_PLACEHOLDER}
                                        alt={shop.username}
                                        onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                                        style={{ width: '36px', height: '36px', borderRadius: '50%', objectFit: 'cover', border: '1px solid #E2E8F0' }}
                                      />
                                      <div>
                                        <div style={{ fontWeight: 700, color: '#0F172A', fontSize: '13.5px' }}>{shop.username}</div>
                                        <div style={{ fontSize: '11.5px', color: '#64748B' }}>#{String(shop.id).padStart(4, '0')}</div>
                                      </div>
                                    </div>
                                  </td>
                                  <td>
                                    <span style={{ fontSize: '12.5px', fontWeight: 600, color: '#334155' }}>🍔 {cat}</span>
                                  </td>
                                  <td style={{ fontSize: '12.5px', color: '#64748B', maxWidth: '200px', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                                    {shop.location || shop.address || 'London, UK'}
                                  </td>
                                  <td>
                                    <span className={`status-pill ${statusNorm}`}>
                                      {statusNorm === 'suspended' ? 'Suspended' : statusNorm === 'deactivated' ? 'Deactivated' : 'Active'}
                                    </span>
                                  </td>
                                  <td style={{ textAlign: 'right' }}>
                                    <button
                                      onClick={(e) => { e.stopPropagation(); setSelectedMerchantId(shop.id); }}
                                      className="btn-saas btn-saas-secondary btn-saas-rect"
                                      style={{ padding: '6px 12px', fontSize: '12px' }}
                                    >
                                      Open Shop <ArrowUpRight size={13} />
                                    </button>
                                  </td>
                                </tr>
                              );
                            })}
                          </tbody>
                        </table>
                      </div>
                    </div>

                    {/* Right: Platform Summary & Quick Shortcuts */}
                    <div style={{ display: 'flex', flexDirection: 'column', gap: '18px' }}>
                      <div className="saas-card" style={{ padding: '20px' }}>
                        <h3 style={{ margin: '0 0 14px 0', fontSize: '15px', fontWeight: 800, color: '#0F172A' }}>Quick Admin Actions</h3>
                        <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
                          <button
                            onClick={openCreateShopModal}
                            className="btn-saas btn-saas-primary btn-saas-rect"
                            style={{ width: '100%', justifyContent: 'flex-start', padding: '11px 14px' }}
                          >
                            <Plus size={16} /> Onboard New Merchant Shop
                          </button>
                          <button
                            onClick={() => { setActiveTab('deal-templates'); setShowTemplateModal(true); }}
                            className="btn-saas btn-saas-secondary btn-saas-rect"
                            style={{ width: '100%', justifyContent: 'flex-start', padding: '11px 14px' }}
                          >
                            <Tag size={15} color="#F05123" /> Create New Deal Template ({dealTemplates.length})
                          </button>
                          <button
                            onClick={() => { setActiveTab('menu-items'); setShowMenuModal(true); }}
                            className="btn-saas btn-saas-secondary btn-saas-rect"
                            style={{ width: '100%', justifyContent: 'flex-start', padding: '11px 14px' }}
                          >
                            <Utensils size={15} color="#2563EB" /> Add Shop Menu Item ({menuItems.length})
                          </button>
                        </div>
                      </div>

                      <div className="saas-card" style={{ padding: '20px' }}>
                        <h3 style={{ margin: '0 0 12px 0', fontSize: '15px', fontWeight: 800, color: '#0F172A' }}>Catalog &amp; Health Summary</h3>
                        <div style={{ display: 'flex', flexDirection: 'column', gap: '12px', fontSize: '13px' }}>
                          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                            <span style={{ color: '#64748B' }}>Active Deal Templates</span>
                            <strong style={{ color: '#0F172A' }}>{dealTemplates.length}</strong>
                          </div>
                          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                            <span style={{ color: '#64748B' }}>Master Shop Menu Items</span>
                            <strong style={{ color: '#0F172A' }}>{menuItems.length}</strong>
                          </div>
                          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                            <span style={{ color: '#64748B' }}>Suspended / Deactivated Shops</span>
                            <strong style={{ color: suspendedOrDeactivatedCount > 0 ? '#E11D48' : '#16A34A' }}>{suspendedOrDeactivatedCount}</strong>
                          </div>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {/* =========================================================
                  PAGE 2: MERCHANT ACCOUNTS (SHOPS & CUSTOMERS)
                  ========================================================= */}
              {activeTab === 'merchants' && (
                <div className="fade-in">
                  {/* Header */}
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', gap: '16px', flexWrap: 'wrap' }}>
                    <div>
                      <h1 style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
                        Merchant Accounts &amp; Directory
                      </h1>
                      <p style={{ fontSize: '13.5px', color: '#64748B', margin: 0 }}>
                        Manage merchant shop profiles, opening hours, reels, posts, and mobile app customers
                      </p>
                    </div>

                    <div style={{ display: 'flex', gap: '10px', alignItems: 'center' }}>
                      <button
                        onClick={openCreateShopModal}
                        className="btn-saas btn-saas-primary"
                        style={{ padding: '10px 18px' }}
                      >
                        <Plus size={16} /> Add New Shop
                      </button>
                    </div>
                  </div>

                  {/* Sub-Navigation & Filters Bar */}
                  <div className="saas-card" style={{ padding: '14px 18px', marginBottom: '20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '14px', flexWrap: 'wrap' }}>
                    {/* Left: Segmented Switcher (Shops vs Customers) */}
                    <div style={{ display: 'flex', backgroundColor: '#F1F5F9', padding: '4px', borderRadius: '10px', gap: '4px' }}>
                      <button
                        type="button"
                        onClick={() => setMerchantSubView('shops')}
                        style={{
                          padding: '7px 16px',
                          borderRadius: '8px',
                          border: 'none',
                          fontSize: '13px',
                          fontWeight: 700,
                          backgroundColor: merchantSubView === 'shops' ? '#FFFFFF' : 'transparent',
                          color: merchantSubView === 'shops' ? '#0F172A' : '#64748B',
                          boxShadow: merchantSubView === 'shops' ? '0 1px 3px rgba(0,0,0,0.08)' : 'none',
                          display: 'inline-flex',
                          alignItems: 'center',
                          gap: '6px'
                        }}
                      >
                        <Store size={14} color={merchantSubView === 'shops' ? '#F05123' : '#64748B'} />
                        Shop Accounts ({shopUsers.length})
                      </button>
                      <button
                        type="button"
                        onClick={() => setMerchantSubView('customers')}
                        style={{
                          padding: '7px 16px',
                          borderRadius: '8px',
                          border: 'none',
                          fontSize: '13px',
                          fontWeight: 700,
                          backgroundColor: merchantSubView === 'customers' ? '#FFFFFF' : 'transparent',
                          color: merchantSubView === 'customers' ? '#0F172A' : '#64748B',
                          boxShadow: merchantSubView === 'customers' ? '0 1px 3px rgba(0,0,0,0.08)' : 'none',
                          display: 'inline-flex',
                          alignItems: 'center',
                          gap: '6px'
                        }}
                      >
                        <Users size={14} color={merchantSubView === 'customers' ? '#2563EB' : '#64748B'} />
                        Customer Accounts ({regularUsers.length})
                      </button>
                    </div>

                    {/* Right: Search + Status Filter + Grid/Table View Toggle */}
                    {merchantSubView === 'shops' && (
                      <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
                        <div style={{ position: 'relative', display: 'flex', alignItems: 'center' }}>
                          <Search size={14} color="#94A3B8" style={{ position: 'absolute', left: '12px' }} />
                          <input
                            type="text"
                            placeholder="Filter shops by name, ID, city..."
                            value={merchantSearch}
                            onChange={(e) => setMerchantSearch(e.target.value)}
                            style={{
                              padding: '8px 12px 8px 34px',
                              borderRadius: '10px',
                              border: '1px solid #CBD5E1',
                              fontSize: '13px',
                              width: '230px'
                            }}
                          />
                        </div>

                        <select
                          value={merchantStatusFilter}
                          onChange={(e) => setMerchantStatusFilter(e.target.value as any)}
                          style={{
                            padding: '8px 12px',
                            borderRadius: '10px',
                            border: '1px solid #CBD5E1',
                            fontSize: '13px',
                            fontWeight: 600,
                            color: '#334155',
                            backgroundColor: '#FFFFFF'
                          }}
                        >
                          <option value="all">All Status ({shopUsers.length})</option>
                          <option value="active">Active ({activeMerchantsCount})</option>
                          <option value="suspended">Suspended</option>
                          <option value="deactivated">Deactivated</option>
                        </select>

                        <div style={{ display: 'flex', backgroundColor: '#F1F5F9', padding: '3px', borderRadius: '8px' }}>
                          <button
                            type="button"
                            onClick={() => setMerchantViewMode('grid')}
                            style={{
                              padding: '5px 10px',
                              borderRadius: '6px',
                              border: 'none',
                              fontSize: '12px',
                              fontWeight: 600,
                              backgroundColor: merchantViewMode === 'grid' ? '#FFFFFF' : 'transparent',
                              color: merchantViewMode === 'grid' ? '#0F172A' : '#64748B'
                            }}
                          >
                            Cards
                          </button>
                          <button
                            type="button"
                            onClick={() => setMerchantViewMode('table')}
                            style={{
                              padding: '5px 10px',
                              borderRadius: '6px',
                              border: 'none',
                              fontSize: '12px',
                              fontWeight: 600,
                              backgroundColor: merchantViewMode === 'table' ? '#FFFFFF' : 'transparent',
                              color: merchantViewMode === 'table' ? '#0F172A' : '#64748B'
                            }}
                          >
                            Table
                          </button>
                        </div>
                      </div>
                    )}
                  </div>

                  {/* SHOPS SUB-VIEW */}
                  {merchantSubView === 'shops' ? (
                    filteredShops.length === 0 ? (
                      <div className="saas-card" style={{ padding: '56px 24px', textAlign: 'center', color: '#64748B' }}>
                        <Store size={42} color="#CBD5E1" style={{ margin: '0 auto 12px auto' }} />
                        <p style={{ fontWeight: 700, fontSize: '16px', color: '#0F172A', margin: '0 0 6px 0' }}>No matching merchant shops</p>
                        <p style={{ fontSize: '13px', margin: '0 0 18px 0' }}>Try clearing your search filter or onboard a new merchant shop.</p>
                        <button onClick={openCreateShopModal} className="btn-saas btn-saas-primary">
                          <Plus size={15} /> Add New Shop
                        </button>
                      </div>
                    ) : merchantViewMode === 'grid' ? (
                      <div className="reels-grid">
                        {filteredShops.map((shop) => (
                          <ShopCard
                            key={shop.id}
                            shop={shop}
                            onSelect={() => setSelectedMerchantId(shop.id)}
                            onEdit={() => openEditShopModal(shop)}
                            onDelete={() => setShopToDelete(shop)}
                          />
                        ))}
                      </div>
                    ) : (
                      <div className="saas-table-container">
                        <table className="saas-table">
                          <thead>
                            <tr>
                              <th>ID</th>
                              <th>Shop Profile</th>
                              <th>Category</th>
                              <th>Email &amp; Credentials</th>
                              <th>Location</th>
                              <th>Status</th>
                              <th style={{ textAlign: 'right' }}>Actions</th>
                            </tr>
                          </thead>
                          <tbody>
                            {filteredShops.map((shop) => {
                              const pb = parseBioMetadata(shop.bio || '');
                              const cat = shop.category || pb.category || 'Restaurant';
                              const statusNorm = (shop.status || 'active').toLowerCase();
                              return (
                                <tr key={shop.id} onClick={() => setSelectedMerchantId(shop.id)} style={{ cursor: 'pointer' }}>
                                  <td style={{ fontWeight: 700, color: '#64748B' }}>#{String(shop.id).padStart(4, '0')}</td>
                                  <td>
                                    <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                                      <img
                                        src={shop.userPhoto || DEFAULT_PLACEHOLDER}
                                        alt=""
                                        onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                                        style={{ width: '38px', height: '38px', borderRadius: '50%', objectFit: 'cover', border: '1px solid #E2E8F0' }}
                                      />
                                      <div>
                                        <div style={{ fontWeight: 700, color: '#0F172A' }}>{shop.username}</div>
                                        <div style={{ fontSize: '11.5px', color: '#64748B' }}>Joined {new Date(shop.created_at || Date.now()).toLocaleDateString('en-GB')}</div>
                                      </div>
                                    </div>
                                  </td>
                                  <td><span style={{ fontWeight: 600 }}>🍔 {cat}</span></td>
                                  <td style={{ fontSize: '12.5px', color: '#475569' }}>{shop.email || pb.email || 'N/A'}</td>
                                  <td style={{ fontSize: '12.5px', color: '#64748B' }}>{shop.location || shop.address || 'London'}</td>
                                  <td>
                                    <span className={`status-pill ${statusNorm}`}>
                                      {statusNorm === 'suspended' ? 'Suspended' : statusNorm === 'deactivated' ? 'Deactivated' : 'Active'}
                                    </span>
                                  </td>
                                  <td style={{ textAlign: 'right' }} onClick={(e) => e.stopPropagation()}>
                                    <div style={{ display: 'inline-flex', gap: '6px' }}>
                                      <button
                                        onClick={() => setSelectedMerchantId(shop.id)}
                                        className="btn-saas btn-saas-secondary btn-saas-rect"
                                        style={{ padding: '6px 10px', fontSize: '12px' }}
                                      >
                                        Manage
                                      </button>
                                      <button
                                        onClick={() => openEditShopModal(shop)}
                                        className="btn-saas btn-saas-secondary btn-saas-rect"
                                        style={{ padding: '6px 9px' }}
                                      >
                                        <Pencil size={13} />
                                      </button>
                                      <button
                                        onClick={() => setShopToDelete(shop)}
                                        className="btn-saas btn-saas-danger-soft btn-saas-rect"
                                        style={{ padding: '6px 9px' }}
                                      >
                                        <Trash2 size={13} />
                                      </button>
                                    </div>
                                  </td>
                                </tr>
                              );
                            })}
                          </tbody>
                        </table>
                      </div>
                    )
                  ) : (
                    /* CUSTOMERS SUB-VIEW */
                    <div className="saas-table-container">
                      <table className="saas-table">
                        <thead>
                          <tr>
                            <th>ID</th>
                            <th>Customer</th>
                            <th>Email</th>
                            <th>Role</th>
                            <th>Joined</th>
                            <th style={{ textAlign: 'right' }}>Actions</th>
                          </tr>
                        </thead>
                        <tbody>
                          {regularUsers.map((u) => (
                            <tr key={u.id}>
                              <td style={{ fontWeight: 700, color: '#64748B' }}>#{u.id}</td>
                              <td>
                                <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                                  <img
                                    src={u.userPhoto || DEFAULT_PLACEHOLDER}
                                    alt={u.username}
                                    onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                                    style={{ width: '34px', height: '34px', borderRadius: '50%', objectFit: 'cover' }}
                                  />
                                  <span style={{ fontWeight: 700, color: '#0F172A' }}>{u.username}</span>
                                </div>
                              </td>
                              <td style={{ color: '#475569' }}>{u.email}</td>
                              <td>
                                <span className="status-pill active" style={{ backgroundColor: '#EFF6FF', color: '#2563EB' }}>
                                  Customer
                                </span>
                              </td>
                              <td style={{ color: '#64748B', fontSize: '12.5px' }}>
                                {u.created_at ? new Date(u.created_at).toLocaleDateString('en-GB') : 'Active'}
                              </td>
                              <td style={{ textAlign: 'right' }}>
                                <button
                                  onClick={() => deleteUser(u.id)}
                                  className="btn-saas btn-saas-danger-soft btn-saas-rect"
                                  style={{ padding: '6px 12px', fontSize: '12px' }}
                                >
                                  <Trash2 size={13} /> Delete
                                </button>
                              </td>
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  )}
                </div>
              )}

              {/* =========================================================
                  PAGE 3: DEAL TEMPLATES
                  ========================================================= */}
              {activeTab === 'deal-templates' && (
                <div className="fade-in">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', gap: '16px', flexWrap: 'wrap' }}>
                    <div>
                      <h1 style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
                        Ready-to-Use Deal Templates ({dealTemplates.length})
                      </h1>
                      <p style={{ fontSize: '13.5px', color: '#64748B', margin: 0 }}>
                        Pre-configured promotional templates that merchants can use for instant campaign launches
                      </p>
                    </div>
                    <button
                      onClick={() => setShowTemplateModal(true)}
                      className="btn-saas btn-saas-primary"
                    >
                      <Plus size={15} /> Add Deal Template
                    </button>
                  </div>

                  {/* Category Filter Pills */}
                  <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', marginBottom: '22px' }}>
                    {[
                      'All Categories',
                      'Burgers & Fast Food',
                      'Chicken & Wings',
                      'Pizza & Italian',
                      'Desserts & Bakery',
                      'Drinks & Mocktails',
                      'Student & Lunch Combos'
                    ].map((cat) => (
                      <button
                        key={cat}
                        onClick={() => setSelectedTemplateCategory(cat)}
                        className="btn-saas"
                        style={{
                          backgroundColor: selectedTemplateCategory === cat ? '#0F172A' : '#FFFFFF',
                          color: selectedTemplateCategory === cat ? '#FFFFFF' : '#475569',
                          borderColor: selectedTemplateCategory === cat ? '#0F172A' : '#E2E8F0',
                          fontSize: '12.5px',
                          padding: '7px 14px'
                        }}
                      >
                        {cat}
                      </button>
                    ))}
                  </div>

                  <div className="reels-grid">
                    {dealTemplates
                      .filter((t) => selectedTemplateCategory === 'All Categories' || t.category === selectedTemplateCategory)
                      .map((tpl) => (
                        <div key={tpl.id} className="saas-card saas-card-hover" style={{ overflow: 'hidden', display: 'flex', flexDirection: 'column' }}>
                          <div style={{ height: '175px', position: 'relative', backgroundColor: '#0F172A', overflow: 'hidden' }}>
                            <img
                              src={tpl.imageUrl || DEFAULT_PLACEHOLDER}
                              alt={tpl.title}
                              onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                              style={{ width: '100%', height: '100%', objectFit: 'cover' }}
                            />
                            <span style={{
                              position: 'absolute',
                              top: '12px',
                              left: '12px',
                              padding: '4px 10px',
                              borderRadius: '999px',
                              backgroundColor: 'rgba(15, 23, 42, 0.78)',
                              color: '#FFFFFF',
                              fontSize: '11px',
                              fontWeight: 700
                            }}>
                              {tpl.category || 'Deal Template'}
                            </span>
                            <span style={{
                              position: 'absolute',
                              bottom: '12px',
                              right: '12px',
                              padding: '5px 12px',
                              borderRadius: '999px',
                              backgroundColor: '#F05123',
                              color: '#FFFFFF',
                              fontSize: '13px',
                              fontWeight: 800,
                              boxShadow: '0 2px 8px rgba(0,0,0,0.25)'
                            }}>
                              {tpl.price}
                            </span>
                          </div>
                          <div style={{ padding: '16px', flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
                            <div>
                              <h3 style={{ margin: '0 0 4px 0', fontSize: '16px', fontWeight: 800, color: '#0F172A' }}>{tpl.title}</h3>
                              <p style={{ margin: '0 0 14px 0', fontSize: '13px', color: '#64748B', lineHeight: 1.4 }}>{tpl.subtitle}</p>
                            </div>
                            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', paddingTop: '12px', borderTop: '1px solid #F1F5F9' }}>
                              <span style={{ fontSize: '11.5px', color: '#94A3B8', fontWeight: 600 }}>Template #{tpl.id}</span>
                              <button
                                onClick={() => deleteTemplate(tpl.id)}
                                className="btn-saas btn-saas-danger-soft btn-saas-rect"
                                style={{ padding: '6px 12px', fontSize: '12px' }}
                              >
                                <Trash2 size={13} /> Delete
                              </button>
                            </div>
                          </div>
                        </div>
                      ))}
                  </div>
                </div>
              )}

              {/* =========================================================
                  PAGE 4: SHOP MENU ITEMS
                  ========================================================= */}
              {activeTab === 'menu-items' && (
                <div className="fade-in">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', gap: '16px', flexWrap: 'wrap' }}>
                    <div>
                      <h1 style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
                        Shop Menu Items ({menuItems.length})
                      </h1>
                      <p style={{ fontSize: '13.5px', color: '#64748B', margin: 0 }}>
                        Manage food &amp; drink catalog items available across merchant shops
                      </p>
                    </div>
                    <button
                      onClick={() => setShowMenuModal(true)}
                      className="btn-saas btn-saas-primary"
                    >
                      <Plus size={15} /> Add Menu Item
                    </button>
                  </div>

                  {/* Filter Bar */}
                  <div className="saas-card" style={{ padding: '14px 18px', marginBottom: '20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}>
                    <div style={{ position: 'relative', flex: 1, minWidth: '240px', maxWidth: '380px' }}>
                      <Search size={15} color="#94A3B8" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)' }} />
                      <input
                        type="text"
                        placeholder="Search menu item name, shop, or description..."
                        value={menuSearchQuery}
                        onChange={(e) => setMenuSearchQuery(e.target.value)}
                        style={{ width: '100%', padding: '9px 12px 9px 36px', borderRadius: '10px', border: '1px solid #CBD5E1', fontSize: '13.5px' }}
                      />
                    </div>

                    <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap' }}>
                      {['All', 'Burgers', 'Chicken & Wings', 'Pizza', 'Sides & Fries', 'Drinks', 'Desserts'].map((cat) => (
                        <button
                          key={cat}
                          onClick={() => setSelectedMenuCategory(cat)}
                          className="btn-saas"
                          style={{
                            padding: '6px 13px',
                            fontSize: '12px',
                            backgroundColor: selectedMenuCategory === cat ? '#0F172A' : '#F8FAFC',
                            color: selectedMenuCategory === cat ? '#FFFFFF' : '#475569',
                            borderColor: selectedMenuCategory === cat ? '#0F172A' : '#E2E8F0'
                          }}
                        >
                          {cat}
                        </button>
                      ))}
                    </div>
                  </div>

                  <div className="saas-table-container">
                    <table className="saas-table">
                      <thead>
                        <tr>
                          <th>Item</th>
                          <th>Category</th>
                          <th>Shop</th>
                          <th>Price</th>
                          <th>Status</th>
                          <th style={{ textAlign: 'right' }}>Action</th>
                        </tr>
                      </thead>
                      <tbody>
                        {menuItems
                          .filter((item) => {
                            const matchesCat = selectedMenuCategory === 'All' || item.category === selectedMenuCategory;
                            const q = menuSearchQuery.toLowerCase();
                            const matchesSearch = !q ||
                              (item.name || '').toLowerCase().includes(q) ||
                              (item.description || '').toLowerCase().includes(q) ||
                              (item.shopName || '').toLowerCase().includes(q);
                            return matchesCat && matchesSearch;
                          })
                          .map((item) => (
                            <tr key={item.id}>
                              <td>
                                <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                                  <img
                                    src={item.imageUrl || DEFAULT_PLACEHOLDER}
                                    alt={item.name}
                                    onError={(e) => { e.currentTarget.src = DEFAULT_PLACEHOLDER; }}
                                    style={{ width: '44px', height: '44px', borderRadius: '10px', objectFit: 'cover', border: '1px solid #E2E8F0' }}
                                  />
                                  <div>
                                    <div style={{ fontWeight: 700, color: '#0F172A', fontSize: '14px' }}>{item.name}</div>
                                    <div style={{ fontSize: '12px', color: '#64748B', maxWidth: '300px', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                                      {item.description}
                                    </div>
                                  </div>
                                </div>
                              </td>
                              <td>
                                <span style={{ padding: '4px 10px', borderRadius: '8px', backgroundColor: '#F1F5F9', color: '#334155', fontSize: '12px', fontWeight: 600 }}>
                                  {item.category}
                                </span>
                              </td>
                              <td style={{ fontWeight: 600, color: '#334155' }}>{item.shopName || 'All Shops'}</td>
                              <td>
                                <span style={{ fontWeight: 800, color: '#16A34A', fontSize: '14px' }}>{item.price}</span>
                              </td>
                              <td>
                                <span className={`status-pill ${item.isAvailable !== false ? 'active' : 'deactivated'}`}>
                                  {item.isAvailable !== false ? 'Available' : 'Sold Out'}
                                </span>
                              </td>
                              <td style={{ textAlign: 'right' }}>
                                <button
                                  onClick={() => deleteMenuItem(item.id)}
                                  className="btn-saas btn-saas-danger-soft btn-saas-rect"
                                  style={{ padding: '6px 12px', fontSize: '12px' }}
                                >
                                  <Trash2 size={13} /> Delete
                                </button>
                              </td>
                            </tr>
                          ))}
                      </tbody>
                    </table>
                  </div>
                </div>
              )}

              {/* =========================================================
                  PAGE 5: NOTIFICATIONS CENTER
                  ========================================================= */}
              {activeTab === 'notifications' && (
                <div className="fade-in">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', gap: '16px', flexWrap: 'wrap' }}>
                    <div>
                      <h1 style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
                        Notifications &amp; Activity Feed
                      </h1>
                      <p style={{ fontSize: '13.5px', color: '#64748B', margin: 0 }}>
                        Recent merchant onboarding, reel uploads, and moderation alerts
                      </p>
                    </div>
                    <div style={{ display: 'flex', gap: '10px' }}>
                      <div style={{ display: 'flex', backgroundColor: '#F1F5F9', padding: '3px', borderRadius: '8px' }}>
                        <button
                          type="button"
                          onClick={() => setNotifFilter('all')}
                          style={{ padding: '5px 12px', borderRadius: '6px', border: 'none', fontSize: '12px', fontWeight: 600, backgroundColor: notifFilter === 'all' ? '#FFFFFF' : 'transparent', color: notifFilter === 'all' ? '#0F172A' : '#64748B' }}
                        >
                          All
                        </button>
                        <button
                          type="button"
                          onClick={() => setNotifFilter('unread')}
                          style={{ padding: '5px 12px', borderRadius: '6px', border: 'none', fontSize: '12px', fontWeight: 600, backgroundColor: notifFilter === 'unread' ? '#FFFFFF' : 'transparent', color: notifFilter === 'unread' ? '#0F172A' : '#64748B' }}
                        >
                          Unread ({unreadNotificationsCount})
                        </button>
                      </div>
                      <button
                        onClick={() => setReadNotifIds(platformNotifications.map((n) => n.id))}
                        className="btn-saas btn-saas-secondary"
                      >
                        <Check size={14} /> Mark All as Read
                      </button>
                    </div>
                  </div>

                  <div className="saas-card" style={{ overflow: 'hidden' }}>
                    {platformNotifications.filter((n) => notifFilter === 'all' || !readNotifIds.includes(n.id)).length === 0 ? (
                      <div style={{ padding: '48px', textAlign: 'center', color: '#64748B' }}>
                        <Bell size={38} color="#CBD5E1" style={{ margin: '0 auto 10px auto' }} />
                        <p style={{ fontWeight: 700, color: '#0F172A', margin: 0 }}>No notifications right now</p>
                      </div>
                    ) : (
                      platformNotifications
                        .filter((n) => notifFilter === 'all' || !readNotifIds.includes(n.id))
                        .map((n, idx, arr) => {
                          const isRead = readNotifIds.includes(n.id);
                          return (
                            <div
                              key={n.id}
                              onClick={() => {
                                if (!isRead) setReadNotifIds([...readNotifIds, n.id]);
                                if (n.shopId) {
                                  setSelectedMerchantId(n.shopId);
                                  setActiveTab('merchants');
                                }
                              }}
                              style={{
                                padding: '16px 22px',
                                borderBottom: idx < arr.length - 1 ? '1px solid #F1F5F9' : 'none',
                                backgroundColor: isRead ? '#FFFFFF' : '#F8FAFC',
                                display: 'flex',
                                alignItems: 'center',
                                justifyContent: 'space-between',
                                gap: '16px',
                                cursor: 'pointer'
                              }}
                            >
                              <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
                                <div style={{
                                  width: '40px',
                                  height: '40px',
                                  borderRadius: '12px',
                                  backgroundColor: n.type === 'content' ? '#FFE4E6' : '#EFF6FF',
                                  color: n.type === 'content' ? '#F43F5E' : '#2563EB',
                                  display: 'flex',
                                  alignItems: 'center',
                                  justifyContent: 'center',
                                  flexShrink: 0
                                }}>
                                  {n.type === 'content' ? <Video size={18} /> : <Store size={18} />}
                                </div>
                                <div>
                                  <div style={{ fontSize: '14px', fontWeight: isRead ? 600 : 800, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px' }}>
                                    {n.title}
                                    {!isRead && <span style={{ width: '7px', height: '7px', borderRadius: '50%', backgroundColor: '#F05123' }} />}
                                  </div>
                                  <div style={{ fontSize: '12.5px', color: '#64748B', marginTop: '2px' }}>{n.desc}</div>
                                </div>
                              </div>
                              <div style={{ fontSize: '12px', color: '#94A3B8', whiteSpace: 'nowrap' }}>{n.time}</div>
                            </div>
                          );
                        })
                    )}
                  </div>
                </div>
              )}

              {/* =========================================================
                  PAGE 6: PLATFORM SETTINGS
                  ========================================================= */}
              {activeTab === 'settings' && (
                <div className="fade-in">
                  <div style={{ marginBottom: '22px' }}>
                    <h1 style={{ fontSize: '24px', fontWeight: 800, color: '#0F172A', margin: '0 0 4px 0', letterSpacing: '-0.02em' }}>
                      Platform Settings &amp; Administration
                    </h1>
                    <p style={{ fontSize: '13.5px', color: '#64748B', margin: 0 }}>
                      Configure B/alt Admin Panel preferences, moderation policies, and system endpoints
                    </p>
                  </div>

                  <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(340px, 1fr))', gap: '20px' }}>
                    <div className="saas-card" style={{ padding: '24px' }}>
                      <h3 style={{ margin: '0 0 14px 0', fontSize: '16px', fontWeight: 800, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px' }}>
                        <ShieldCheck size={18} color="#F05123" /> Administrator Profile
                      </h3>
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '12px', fontSize: '13.5px' }}>
                        <div style={{ padding: '12px', backgroundColor: '#F8FAFC', borderRadius: '10px', border: '1px solid #E2E8F0' }}>
                          <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase' }}>Role</div>
                          <div style={{ fontWeight: 700, color: '#0F172A', marginTop: '2px' }}>Super Administrator (Full Access)</div>
                        </div>
                        <div style={{ padding: '12px', backgroundColor: '#F8FAFC', borderRadius: '10px', border: '1px solid #E2E8F0' }}>
                          <div style={{ fontSize: '11px', fontWeight: 700, color: '#64748B', textTransform: 'uppercase' }}>Connected API Server</div>
                          <div style={{ fontWeight: 600, color: '#2563EB', marginTop: '2px' }}>{window.location.origin}/api</div>
                        </div>
                      </div>
                    </div>

                    <div className="saas-card" style={{ padding: '24px' }}>
                      <h3 style={{ margin: '0 0 14px 0', fontSize: '16px', fontWeight: 800, color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px' }}>
                        <Sparkles size={18} color="#16A34A" /> Content &amp; Moderation Status
                      </h3>
                      <div style={{ display: 'flex', flexDirection: 'column', gap: '12px', fontSize: '13.5px' }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', padding: '12px', backgroundColor: '#F8FAFC', borderRadius: '10px', border: '1px solid #E2E8F0' }}>
                          <span style={{ color: '#475569', fontWeight: 600 }}>Auto-Publish Verified Shop Reels</span>
                          <span className="status-pill active">Enabled</span>
                        </div>
                        <div style={{ display: 'flex', justifyContent: 'space-between', padding: '12px', backgroundColor: '#F8FAFC', borderRadius: '10px', border: '1px solid #E2E8F0' }}>
                          <span style={{ color: '#475569', fontWeight: 600 }}>Real-Time Comment Moderation</span>
                          <span className="status-pill active">Active</span>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              )}
            </>
          )}
        </main>
      </div>

      {/* =========================================================
          MODALS (CREATE / EDIT SHOP, MAP PICKER, DEAL TEMPLATE, MENU ITEM, DELETE CONFIRM)
          ========================================================= */}

      {/* 1. ADD / EDIT SHOP MODAL */}
      {showShopModal && (
        <div style={{ position: 'fixed', inset: 0, backgroundColor: 'rgba(15, 23, 42, 0.65)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1000, padding: '20px' }}>
          <div style={{ backgroundColor: '#FFFFFF', borderRadius: '18px', width: '100%', maxWidth: '820px', maxHeight: '90vh', overflowY: 'auto', padding: '28px', boxShadow: '0 25px 50px -12px rgba(0, 0, 0, 0.25)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
              <h2 style={{ margin: 0, fontSize: '20px', fontWeight: 800, color: '#0F172A' }}>
                {editingShopId ? 'Edit Shop Profile' : 'Onboard New Merchant Shop'}
              </h2>
              <button onClick={() => setShowShopModal(false)} style={{ background: 'none', border: 'none', color: '#64748B' }}>
                <X size={20} />
              </button>
            </div>

            <form onSubmit={handleSaveShop}>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Shop Name *</label>
                  <input type="text" value={shopUsername} onChange={(e) => setShopUsername(e.target.value)} required placeholder="e.g. Mcdonalds" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Business Category</label>
                  <input type="text" value={shopCategory} onChange={(e) => setShopCategory(e.target.value)} placeholder="e.g. Chicken Burger" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Shop Login Email *</label>
                  <input type="email" value={shopEmail} onChange={(e) => setShopEmail(e.target.value)} required placeholder="shop@mydd.app" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>
                    {editingShopId ? 'Password (leave blank to keep current)' : 'Password *'}
                  </label>
                  <input type="password" value={shopPassword} onChange={(e) => setShopPassword(e.target.value)} required={!editingShopId} placeholder="••••••••" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Phone Number</label>
                  <input type="text" value={shopPhone} onChange={(e) => setShopPhone(e.target.value)} placeholder="+44 20 7946 0921" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Website URL</label>
                  <input type="text" value={shopWebsite} onChange={(e) => setShopWebsite(e.target.value)} placeholder="www.mcdonalds.com" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
              </div>

              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Bio / Tagline</label>
                <input type="text" value={shopBio} onChange={(e) => setShopBio(e.target.value)} placeholder="Fast Food • Fresh Burgers & Deals" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>City / Location</label>
                  <input type="text" value={shopLocation} onChange={(e) => setShopLocation(e.target.value)} placeholder="London, UK" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Full Street Address</label>
                  <input type="text" value={shopAddress} onChange={(e) => setShopAddress(e.target.value)} placeholder="Johanna St Lower Marsh, London SE1 7RH, UK" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13.5px' }} />
                </div>
              </div>

              <div style={{ marginBottom: '16px' }}>
                <WeeklyHoursEditor value={shopOpeningHours} onChange={setShopOpeningHours} />
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '16px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Cover Banner URL</label>
                  <div style={{ display: 'flex', gap: '8px' }}>
                    <input type="text" value={shopCoverImage} onChange={(e) => setShopCoverImage(e.target.value)} placeholder="https://..." style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }} />
                    <button type="button" onClick={() => shopCoverInputRef.current?.click()} className="btn-saas btn-saas-secondary btn-saas-rect">
                      <Upload size={14} /> {isUploadingShopCover ? '...' : 'Upload'}
                    </button>
                    <input ref={shopCoverInputRef} type="file" accept="image/*" style={{ display: 'none' }} onChange={(e) => { if (e.target.files?.[0]) handleShopModalFileUpload(e.target.files[0], 'cover'); }} />
                  </div>
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, color: '#334155', marginBottom: '6px' }}>Shop Logo URL</label>
                  <div style={{ display: 'flex', gap: '8px' }}>
                    <input type="text" value={shopPhoto} onChange={(e) => setShopPhoto(e.target.value)} placeholder="https://..." style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '13px' }} />
                    <button type="button" onClick={() => shopAvatarInputRef.current?.click()} className="btn-saas btn-saas-secondary btn-saas-rect">
                      <Upload size={14} /> {isUploadingShopAvatar ? '...' : 'Upload'}
                    </button>
                    <input ref={shopAvatarInputRef} type="file" accept="image/*" style={{ display: 'none' }} onChange={(e) => { if (e.target.files?.[0]) handleShopModalFileUpload(e.target.files[0], 'avatar'); }} />
                  </div>
                </div>
              </div>

              <div style={{ marginBottom: '18px' }}>
                <div
                  onClick={() => setShowMapModal(true)}
                  style={{ padding: '12px 16px', borderRadius: '10px', border: '1.5px dashed #CBD5E1', backgroundColor: '#F8FAFC', cursor: 'pointer', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}
                >
                  <span style={{ fontSize: '13px', fontWeight: 600, color: '#334155' }}>
                    📍 {shopLocation || 'Click to pick exact shop GPS coordinates on map'} ({shopLatitude.toFixed(4)}, {shopLongitude.toFixed(4)})
                  </span>
                  <span style={{ fontSize: '12px', fontWeight: 700, color: '#F05123' }}>Pick on Map 📍</span>
                </div>
              </div>

              <div style={{ display: 'flex', gap: '12px' }}>
                <button type="button" onClick={() => setShowShopModal(false)} style={{ flex: 1, padding: '12px', borderRadius: '10px', border: 'none', backgroundColor: '#F1F5F9', color: '#475569', fontWeight: 700 }}>
                  Cancel
                </button>
                <button type="submit" className="btn-saas btn-saas-primary btn-saas-rect" style={{ flex: 2, padding: '12px', fontSize: '14px' }}>
                  {editingShopId ? 'Save Shop Changes' : 'Create Shop Account'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* 2. MAP MODAL FOR SHOP */}
      {showMapModal && (
        <div style={{ position: 'fixed', inset: 0, backgroundColor: 'rgba(15, 23, 42, 0.7)', backdropFilter: 'blur(4px)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1100, padding: '20px' }}>
          <div style={{ backgroundColor: 'white', padding: '24px', borderRadius: '18px', width: '100%', maxWidth: '560px', maxHeight: '90vh', overflowY: 'auto', position: 'relative' }}>
            <button onClick={() => setShowMapModal(false)} style={{ position: 'absolute', top: '18px', right: '18px', background: '#F1F5F9', border: 'none', borderRadius: '50%', width: '32px', height: '32px', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <X size={16} />
            </button>
            <h3 style={{ margin: '0 0 12px 0', fontSize: '18px', fontWeight: 800 }}>Select Store Location</h3>
            <form onSubmit={(e) => { e.preventDefault(); handleMapSearch(mapSearchQuery); setShowSuggestions(false); }} style={{ display: 'flex', gap: '8px', marginBottom: '14px', position: 'relative' }}>
              <input type="text" value={mapSearchQuery} onChange={(e) => handleSearchInputChange(e.target.value)} placeholder="Search city or street..." style={{ flex: 1, padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              <button type="submit" className="btn-saas btn-saas-primary btn-saas-rect">{isGeocoding ? '...' : 'Search'}</button>
              {showSuggestions && suggestions.length > 0 && (
                <div style={{ position: 'absolute', top: '44px', left: 0, right: 0, backgroundColor: '#FFFFFF', borderRadius: '10px', border: '1px solid #CBD5E1', boxShadow: '0 10px 25px rgba(0,0,0,0.15)', zIndex: 20 }}>
                  {suggestions.map((s, idx) => (
                    <div key={idx} onClick={() => { setShopLocation(s.name); setShopAddress(s.address); setShopLatitude(s.lat); setShopLongitude(s.lng); setShowSuggestions(false); }} style={{ padding: '8px 12px', cursor: 'pointer', borderBottom: '1px solid #F1F5F9', fontSize: '12.5px' }}>
                      <strong>📍 {s.name}</strong> — {s.address}
                    </div>
                  ))}
                </div>
              )}
            </form>
            {searchResults.length > 0 && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: '4px', marginBottom: '10px' }}>
                {searchResults.map((res, idx) => (
                  <div key={idx} onClick={() => { setShopLocation(res.name); setShopAddress(res.address); setShopLatitude(res.lat); setShopLongitude(res.lng); }} style={{ padding: '6px 10px', borderRadius: '6px', backgroundColor: '#FFF7ED', border: '1px solid #FED7AA', fontSize: '12px', cursor: 'pointer' }}>
                    <strong>📍 {res.name}</strong> ({res.address})
                  </div>
                ))}
              </div>
            )}
            <div style={{ height: '250px', borderRadius: '12px', overflow: 'hidden', border: '1px solid #CBD5E1', marginBottom: '14px' }}>
              <iframe
                title="Shop Location Map"
                width="100%"
                height="100%"
                style={{ border: 0 }}
                src={`https://www.openstreetmap.org/export/embed.html?bbox=${shopLongitude - 0.03}%2C${shopLatitude - 0.03}%2C${shopLongitude + 0.03}%2C${shopLatitude + 0.03}&layer=mapnik&marker=${shopLatitude}%2C${shopLongitude}`}
              />
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: '6px', marginBottom: '16px' }}>
              {presetLocations.map((loc, i) => (
                <div key={i} onClick={() => { setShopLocation(loc.name); setShopAddress(loc.address); setShopLatitude(loc.lat); setShopLongitude(loc.lng); }} style={{ padding: '8px 12px', borderRadius: '8px', border: '1px solid #E2E8F0', cursor: 'pointer', fontSize: '12.5px' }}>
                  <strong>📍 {loc.name}</strong> — {loc.address}
                </div>
              ))}
            </div>
            <button type="button" onClick={() => setShowMapModal(false)} className="btn-saas btn-saas-dark btn-saas-rect" style={{ width: '100%', padding: '11px' }}>
              Confirm Location
            </button>
          </div>
        </div>
      )}

      {/* 3. ADD DEAL TEMPLATE MODAL */}
      {showTemplateModal && (
        <div style={{ position: 'fixed', inset: 0, backgroundColor: 'rgba(15, 23, 42, 0.65)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1000, padding: '20px' }}>
          <div style={{ backgroundColor: '#FFFFFF', borderRadius: '18px', width: '100%', maxWidth: '480px', padding: '28px' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '18px' }}>
              <h2 style={{ margin: 0, fontSize: '19px', fontWeight: 800 }}>Create Deal Template</h2>
              <button onClick={() => setShowTemplateModal(false)} style={{ background: 'none', border: 'none', color: '#64748B' }}><X size={20} /></button>
            </div>
            <form onSubmit={handleAddTemplate}>
              <div style={{ marginBottom: '12px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Deal Title *</label>
                <input type="text" value={tplTitle} onChange={(e) => setTplTitle(e.target.value)} required placeholder="e.g. 2-for-1 Zinger Burger" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ marginBottom: '12px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Subtitle / Offer Details *</label>
                <input type="text" value={tplSubtitle} onChange={(e) => setTplSubtitle(e.target.value)} required placeholder="Includes regular fries & drink" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px', marginBottom: '12px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Price / Discount *</label>
                  <input type="text" value={tplPrice} onChange={(e) => setTplPrice(e.target.value)} required placeholder="£6.99" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Category</label>
                  <select value={tplCategory} onChange={(e) => setTplCategory(e.target.value)} style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', backgroundColor: '#FFFFFF' }}>
                    <option value="Burgers & Fast Food">Burgers &amp; Fast Food</option>
                    <option value="Chicken & Wings">Chicken &amp; Wings</option>
                    <option value="Pizza & Italian">Pizza &amp; Italian</option>
                    <option value="Desserts & Bakery">Desserts &amp; Bakery</option>
                    <option value="Drinks & Mocktails">Drinks &amp; Mocktails</option>
                    <option value="Student & Lunch Combos">Student &amp; Lunch Combos</option>
                  </select>
                </div>
              </div>
              <div style={{ marginBottom: '18px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Image URL</label>
                <input type="text" value={tplImageUrl} onChange={(e) => setTplImageUrl(e.target.value)} placeholder="https://..." style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ display: 'flex', gap: '10px' }}>
                <button type="button" onClick={() => setShowTemplateModal(false)} style={{ flex: 1, padding: '11px', borderRadius: '10px', border: 'none', backgroundColor: '#F1F5F9', fontWeight: 700 }}>Cancel</button>
                <button type="submit" className="btn-saas btn-saas-primary btn-saas-rect" style={{ flex: 2, padding: '11px' }}>Save Template</button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* 4. ADD MENU ITEM MODAL */}
      {showMenuModal && (
        <div style={{ position: 'fixed', inset: 0, backgroundColor: 'rgba(15, 23, 42, 0.65)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1000, padding: '20px' }}>
          <div style={{ backgroundColor: '#FFFFFF', borderRadius: '18px', width: '100%', maxWidth: '480px', padding: '28px' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '18px' }}>
              <h2 style={{ margin: 0, fontSize: '19px', fontWeight: 800 }}>Add Shop Menu Item</h2>
              <button onClick={() => setShowMenuModal(false)} style={{ background: 'none', border: 'none', color: '#64748B' }}><X size={20} /></button>
            </div>
            <form onSubmit={handleAddMenuItem}>
              <div style={{ marginBottom: '12px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Item Name *</label>
                <input type="text" value={menuName} onChange={(e) => setMenuName(e.target.value)} required placeholder="e.g. Spicy Chicken Burger" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px', marginBottom: '12px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Price *</label>
                  <input type="text" value={menuPrice} onChange={(e) => setMenuPrice(e.target.value)} required placeholder="£5.49" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Category</label>
                  <select value={menuCategory} onChange={(e) => setMenuCategory(e.target.value)} style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', backgroundColor: '#FFFFFF' }}>
                    <option value="Burgers">Burgers</option>
                    <option value="Chicken & Wings">Chicken &amp; Wings</option>
                    <option value="Pizza">Pizza</option>
                    <option value="Sides & Fries">Sides &amp; Fries</option>
                    <option value="Drinks">Drinks</option>
                    <option value="Desserts">Desserts</option>
                  </select>
                </div>
              </div>
              <div style={{ marginBottom: '12px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Assign to Shop</label>
                <input type="text" value={menuShopName} onChange={(e) => setMenuShopName(e.target.value)} placeholder="All Shops" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ marginBottom: '12px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Description</label>
                <textarea value={menuDescription} onChange={(e) => setMenuDescription(e.target.value)} rows={2} placeholder="Crispy fillet with lettuce & signature sauce" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '12.5px', fontWeight: 600, marginBottom: '6px' }}>Image URL</label>
                <input type="text" value={menuImageUrl} onChange={(e) => setMenuImageUrl(e.target.value)} placeholder="https://..." style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1' }} />
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '18px' }}>
                <input type="checkbox" id="menuAvail" checked={menuIsAvailable} onChange={(e) => setMenuIsAvailable(e.target.checked)} />
                <label htmlFor="menuAvail" style={{ fontSize: '13px', color: '#334155', fontWeight: 500, cursor: 'pointer' }}>Available in shop menu</label>
              </div>
              <div style={{ display: 'flex', gap: '10px' }}>
                <button type="button" onClick={() => setShowMenuModal(false)} style={{ flex: 1, padding: '11px', borderRadius: '10px', border: 'none', backgroundColor: '#F1F5F9', fontWeight: 700 }}>Cancel</button>
                <button type="submit" className="btn-saas btn-saas-primary btn-saas-rect" style={{ flex: 2, padding: '11px' }}>Add Menu Item</button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* 5. DELETE SHOP CONFIRMATION MODAL (FROM LIST) */}
      {shopToDelete && (
        <div style={{ position: 'fixed', inset: 0, backgroundColor: 'rgba(15, 23, 42, 0.72)', backdropFilter: 'blur(4px)', display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 1200, padding: '20px' }}>
          <div style={{ backgroundColor: 'white', borderRadius: '18px', width: '100%', maxWidth: '450px', padding: '28px', textAlign: 'center' }}>
            <div style={{ width: '56px', height: '56px', borderRadius: '50%', backgroundColor: '#FEE2E2', color: '#DC2626', display: 'flex', alignItems: 'center', justifyContent: 'center', margin: '0 auto 14px auto' }}>
              <AlertTriangle size={28} />
            </div>
            <h3 style={{ margin: '0 0 8px 0', fontSize: '19px', fontWeight: 800, color: '#0F172A' }}>Delete Merchant Shop?</h3>
            <p style={{ margin: '0 0 20px 0', fontSize: '13.5px', color: '#64748B', lineHeight: 1.5 }}>
              Permanently delete <strong style={{ color: '#0F172A' }}>{shopToDelete.username}</strong> (#{String(shopToDelete.id).padStart(4, '0')}) and all its reels, posts, likes, and comments?
            </p>
            <div style={{ display: 'flex', gap: '12px' }}>
              <button onClick={() => setShopToDelete(null)} disabled={isDeletingShopFromList} style={{ flex: 1, padding: '11px', borderRadius: '10px', border: 'none', backgroundColor: '#F1F5F9', fontWeight: 700 }}>
                Cancel
              </button>
              <button onClick={handleConfirmDeleteShopFromList} disabled={isDeletingShopFromList} style={{ flex: 1.2, padding: '11px', borderRadius: '10px', border: 'none', backgroundColor: '#DC2626', color: 'white', fontWeight: 700 }}>
                {isDeletingShopFromList ? 'Deleting...' : 'Yes, Delete Shop'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* =========================================================
          FLOATING TOAST NOTIFICATIONS
          ========================================================= */}
      <div style={{ position: 'fixed', bottom: '24px', right: '24px', display: 'flex', flexDirection: 'column', gap: '10px', zIndex: 2000 }}>
        {toasts.map((t) => (
          <div
            key={t.id}
            className="fade-in"
            style={{
              padding: '12px 18px',
              borderRadius: '12px',
              backgroundColor: t.type === 'error' ? '#991B1B' : '#0F172A',
              color: '#FFFFFF',
              fontSize: '13px',
              fontWeight: 600,
              boxShadow: '0 10px 25px rgba(15, 23, 42, 0.25)',
              display: 'flex',
              alignItems: 'center',
              gap: '8px'
            }}
          >
            {t.type === 'error' ? <AlertCircle size={16} color="#FCA5A5" /> : <CheckCircle size={16} color="#4ADE80" />}
            <span>{t.message}</span>
          </div>
        ))}
      </div>
    </div>
  );
}

export default function App() {
  const [token, setToken] = useState<string | null>(localStorage.getItem('admin_token'));

  const handleLogin = (newToken: string) => {
    localStorage.setItem('admin_token', newToken);
    setToken(newToken);
  };

  const handleLogout = () => {
    localStorage.removeItem('admin_token');
    setToken(null);
  };

  return token ? <Dashboard token={token} onLogout={handleLogout} /> : <Login onLogin={handleLogin} />;
}
