import React, { useState } from 'react';
import axios from 'axios';
import {
  AlertCircle, Store, Eye, EyeOff,
  ShieldCheck, Play, ChevronRight
} from 'lucide-react';

const API_BASE = window.location.origin.includes('localhost:5173') 
  ? 'http://localhost:3001/api' 
  : (window.location.origin.includes('localhost') ? `${window.location.origin}/api` : '/api');

const DEFAULT_PLACEHOLDER = '/placeholder.png';

export function parseBioMetadata(rawBio: string) {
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
export function Login({ onLogin }: { onLogin: (token: string) => void }) {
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
export function ShopCard({
  shop,
  onSelect,
}: {
  shop: any;
  onSelect: () => void;
  onEdit?: () => void;
  onDelete?: () => void;
  onToggleRewards?: (shop: any) => void;
}) {
  const parsedBio = parseBioMetadata(shop.bio || '');
  const effectiveCover = shop.coverImage || shop.cover || parsedBio.coverImage || DEFAULT_PLACEHOLDER;
  const rawCategory = (
    (parsedBio.bio && parsedBio.bio.trim().length > 0 && parsedBio.bio.trim().length <= 32
      ? parsedBio.bio.trim()
      : '') ||
    shop.category ||
    parsedBio.category ||
    'Fast Food'
  ).trim();

  // Format category neatly (e.g. "fast food" -> "Fast Food")
  const effectiveCategory = rawCategory.replace(/\b\w/g, (char: string) => char.toUpperCase());
  const isCafeCategory = /cafe|coffee|beverage|tea|bakery|drink|dessert/i.test(
    `${effectiveCategory} ${shop.category || ''} ${parsedBio.category || ''}`
  );

  const statusNormalized = (shop.status || 'active').toLowerCase();
  const statusLabel =
    statusNormalized === 'suspended'
      ? 'Suspended'
      : statusNormalized === 'deactivated'
      ? 'Deactivated'
      : 'Active';

  const statusBg =
    statusNormalized === 'suspended'
      ? '#FEF3C7'
      : statusNormalized === 'deactivated'
      ? '#FEE2E2'
      : '#E8FBF3';
  const statusColor =
    statusNormalized === 'suspended'
      ? '#D97706'
      : statusNormalized === 'deactivated'
      ? '#DC2626'
      : '#059669';
  const statusDotColor =
    statusNormalized === 'suspended'
      ? '#F59E0B'
      : statusNormalized === 'deactivated'
      ? '#EF4444'
      : '#10B981';

  const displayShopId = shop.shopId
    ? `#${String(shop.shopId).replace(/^#/, '')}`
    : `#${String(shop.id).padStart(4, '0')}`;

  return (
    <div
      onClick={onSelect}
      className="saas-card saas-card-hover"
      style={{
        backgroundColor: '#FFFFFF',
        borderRadius: '14px',
        border: '1px solid #EEF2F6',
        boxShadow: '0 4px 20px rgba(15, 23, 42, 0.04)',
        padding: '8px 8px 12px 8px',
        display: 'flex',
        flexDirection: 'column',
        cursor: 'pointer',
        position: 'relative',
      }}
    >
      {/* Top Cover Banner */}
      <div
        style={{
          height: '104px',
          width: '100%',
          backgroundColor: '#E2E8F0',
          borderRadius: '10px',
          position: 'relative',
          overflow: 'hidden',
        }}
      >
        <img
          src={effectiveCover}
          alt={shop.username}
          onError={(e) => {
            e.currentTarget.src = DEFAULT_PLACEHOLDER;
          }}
          style={{
            width: '100%',
            height: '100%',
            objectFit: 'cover',
            display: 'block',
          }}
        />

        {/* Top-Right Status Pill */}
        <span
          style={{
            position: 'absolute',
            top: '8px',
            right: '8px',
            display: 'inline-flex',
            alignItems: 'center',
            gap: '5px',
            padding: '3px 9px',
            borderRadius: '999px',
            fontSize: '11px',
            fontWeight: 600,
            backgroundColor: statusBg,
            color: statusColor,
            boxShadow: '0 2px 8px rgba(0, 0, 0, 0.12)',
            lineHeight: 1.2,
          }}
        >
          <span
            style={{
              width: '6px',
              height: '6px',
              borderRadius: '50%',
              backgroundColor: statusDotColor,
              display: 'inline-block',
            }}
          />
          {statusLabel}
        </span>
      </div>

      {/* Card Body */}
      <div
        style={{
          padding: '0 4px',
          flex: 1,
          display: 'flex',
          flexDirection: 'column',
          justifyContent: 'space-between',
        }}
      >
        <div>
          {/* Overlapping Circular Brand Avatar */}
          <div
            style={{
              marginTop: '-28px',
              marginLeft: '4px',
              marginBottom: '6px',
              position: 'relative',
              zIndex: 2,
              width: '52px',
              height: '52px',
              borderRadius: '50%',
              backgroundColor: '#FFFFFF',
              padding: '3px',
              boxShadow: '0 4px 12px rgba(15, 23, 42, 0.08)',
              flexShrink: 0,
            }}
          >
            <div
              style={{
                width: '100%',
                height: '100%',
                borderRadius: '50%',
                overflow: 'hidden',
                backgroundColor: '#F8FAFC',
              }}
            >
              <img
                src={shop.userPhoto || DEFAULT_PLACEHOLDER}
                alt={shop.username}
                onError={(e) => {
                  e.currentTarget.src = DEFAULT_PLACEHOLDER;
                }}
                style={{
                  width: '100%',
                  height: '100%',
                  objectFit: 'cover',
                  display: 'block',
                }}
              />
            </div>
          </div>

          {/* Shop Name */}
          <h3
            style={{
              margin: '0 0 4px 2px',
              fontSize: '14.5px',
              fontWeight: 700,
              color: '#1E293B',
              letterSpacing: '-0.01em',
              display: 'flex',
              alignItems: 'center',
              gap: '5px',
              overflow: 'hidden',
              textOverflow: 'ellipsis',
              whiteSpace: 'nowrap',
            }}
          >
            <span style={{ overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {shop.username}
            </span>
            {shop.isVerified && <ShieldCheck size={14} color="#2563EB" style={{ flexShrink: 0 }} />}
          </h3>

          {/* Category Row with Icon */}
          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              gap: '6px',
              margin: '0 0 10px 2px',
              fontSize: '12px',
              fontWeight: 500,
              color: '#64748B',
            }}
          >
            {isCafeCategory ? (
              <svg
                width="14"
                height="14"
                viewBox="0 0 24 24"
                fill="currentColor"
                style={{ color: '#64748B', flexShrink: 0 }}
              >
                <path d="M4 5h12v7a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V5zm14 2h1.5a2.5 2.5 0 0 1 0 5H18V7zM3 19h15v2H3v-2z" />
              </svg>
            ) : (
              <svg
                width="13"
                height="13"
                viewBox="0 0 24 24"
                fill="currentColor"
                style={{ color: '#64748B', flexShrink: 0 }}
              >
                <path d="M11 9H9V2H7v7H5V2H3v7c0 2.12 1.66 3.84 3.75 3.97V22h2.5v-9.03C11.34 12.84 13 11.12 13 9V2h-2v7zm5-3v8h2.5v8H21V2c-2.76 0-5 2.24-5 4z" />
              </svg>
            )}
            <span
              style={{
                overflow: 'hidden',
                textOverflow: 'ellipsis',
                whiteSpace: 'nowrap',
              }}
            >
              {effectiveCategory}
            </span>
          </div>
        </div>

        {/* Bottom Shop ID Action Box */}
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            padding: '7px 10px',
            backgroundColor: '#F8FAFC',
            borderRadius: '9px',
            border: '1px solid #F1F5F9',
          }}
        >
          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              gap: '8px',
              overflow: 'hidden',
            }}
          >
            <Store
              size={15}
              color="#64748B"
              strokeWidth={2}
              style={{ flexShrink: 0 }}
            />
            <div
              style={{
                display: 'flex',
                flexDirection: 'column',
                gap: '0px',
                overflow: 'hidden',
              }}
            >
              <span
                style={{
                  fontSize: '10px',
                  fontWeight: 500,
                  color: '#94A3B8',
                  lineHeight: 1.2,
                }}
              >
                Shop ID
              </span>
              <span
                style={{
                  fontSize: '12px',
                  fontWeight: 700,
                  color: '#334155',
                  lineHeight: 1.25,
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                  whiteSpace: 'nowrap',
                }}
              >
                {displayShopId}
              </span>
            </div>
          </div>

          <ChevronRight
            size={14}
            color="#64748B"
            strokeWidth={2.2}
            style={{ flexShrink: 0 }}
          />
        </div>
      </div>
    </div>
  );
}
