import { useState, useEffect } from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import axios from 'axios';
import { LayoutDashboard, LogOut, X, Users, Store, Search, MapPin, Pencil, Trash2, Plus, Tag, Utensils, Check } from 'lucide-react';
import './App.css';

const API_BASE = window.location.hostname === 'localhost' ? 'http://localhost:3000/api' : '/api';

// --- Login Component ---
function Login({ onLogin }: { onLogin: (token: string) => void }) {
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  
  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      const res = await axios.post(`${API_BASE}/auth/admin-login`, {
        username,
        password
      });
      if (res.data && res.data.token) {
        onLogin(res.data.token);
      } else {
        setError('Invalid server response structure');
      }
    } catch (err: any) {
      setError(err.response?.data?.error || 'Login failed. Ensure backend is running.');
    }
  };

  return (
    <div className="login-container">
      <div className="login-box">
        <h2>Admin Panel Login</h2>
        {error && <p className="error">{error}</p>}
        <form onSubmit={handleLogin}>
          <div className="form-group">
            <label>Username</label>
            <input 
              type="text" 
              value={username} 
              onChange={(e) => setUsername(e.target.value)} 
              placeholder="admin" 
              required 
            />
          </div>
          <div className="form-group">
            <label>Password</label>
            <input 
              type="password" 
              value={password} 
              onChange={(e) => setPassword(e.target.value)} 
              placeholder="••••••••" 
              required 
            />
          </div>
          <button type="submit">Login</button>
        </form>
      </div>
    </div>
  );
}

const DEFAULT_DEAL_TEMPLATES: Record<string, any[]> = {
  'Recommended': [
    { id: 'curry-meal', title: 'Curry, Rice & Naan Deal', description: 'Complete single meal', product: 'Chicken Tikka Masala', price: '£13.99', channel: 'In restaurant only', buy: 'Chicken Tikka Masala', get: 'Rice & Naan' },
    { id: 'biryani-combo', title: 'Biryani & Starter Combo', description: 'Selected biryani and starter', product: 'Chicken Biryani & Samosa', price: '£14.99', channel: 'In restaurant & Takeaway', buy: 'Chicken Biryani', get: 'Samosa Starter' },
    { id: 'free-naan', title: 'Free Naan with Any Curry', description: 'Selected breads', product: 'Chicken Tikka Masala', price: '£11.99', channel: 'App, delivery & collection', buy: 'Chicken Tikka Masala', get: 'Garlic Naan' },
    { id: 'family-feast', title: 'Family Curry Feast', description: 'Serves four', product: 'Family Feast Bundle', price: '£29.99', channel: 'In restaurant only', buy: '4 Curries & Rice', get: 'Naans & Drinks' }
  ],
  'Meal deals': [
    { id: 'burger-meal', title: 'Burger, Fries & Drink Deal', description: 'Burger + fries + drink', product: 'Classic Smash Burger', price: '£11.99', channel: 'App, delivery & collection', buy: 'Smash Burger', get: 'Fries & Drink' },
    { id: 'pizza-wings', title: 'Pizza & Wings Combo', description: 'Medium Pizza + 6 Wings', product: 'Pepperoni Pizza & Wings', price: '£16.99', channel: 'Delivery & Takeaway', buy: 'Medium Pizza', get: '6 Wings' }
  ],
  'Buy more, save more': [
    { id: 'bogo-biryani', title: 'Buy 1 Get 1 Free Biryani', description: 'Buy 1 Get 1 Free', product: 'Chicken Biryani', price: '£10.99', channel: 'In restaurant & Takeaway', buy: 'Chicken Biryani', get: 'Pepsi 25ml' },
    { id: 'two-curries', title: 'Any 2 Curries for £20', description: 'Selected main curries', product: '2 Main Curries', price: '£20.00', channel: 'In restaurant only', buy: '1st Curry', get: '2nd Curry' }
  ],
  'Free extras': [
    { id: 'free-drink', title: 'Free Soft Drink with Meal', description: 'Refreshing drink add-on', product: 'Main Meal Package', price: '£8.99', channel: 'App, delivery & collection', buy: 'Main Meal', get: 'Soft Drink' },
    { id: 'free-starter', title: 'Free Starter over £20', description: 'Automatic basket reward', product: 'Main Orders', price: '£20.00', channel: 'Delivery & Takeaway', buy: 'Main Dishes', get: 'Free Starter' }
  ],
  'Quiet-time offers': [
    { id: 'curry-night', title: 'Wednesday Curry Night', description: 'Repeats every Wednesday', product: 'Special Curry Set', price: '£10.50', channel: 'In restaurant only', buy: 'Curry Set', get: '20% Discount' },
    { id: 'lunch-box', title: 'Lunch Box Special', description: 'Mon-Fri 12 PM - 3 PM', product: 'Express Lunch Box', price: '£8.50', channel: 'Collection only', buy: 'Lunch Box', get: 'Discounted Price' }
  ]
};

const DEFAULT_MENU_ITEMS: any[] = [
  { id: 1, name: 'Chicken Tikka Masala', price: '£12.99', category: 'Curries', description: 'Creamy tikka masala with spiced chicken' },
  { id: 2, name: 'Chicken Biryani', price: '£10.99', category: 'Rice', description: 'Fragrant basmati rice with tender chicken' },
  { id: 3, name: 'Garlic Naan', price: '£3.50', category: 'Breads', description: 'Freshly baked garlic naan' },
  { id: 4, name: 'Classic Smash Burger', price: '£9.99', category: 'Burgers', description: 'Juicy smash beef burger with cheese' },
  { id: 5, name: 'Pepperoni Pizza', price: '£13.50', category: 'Pizzas', description: 'Stone-baked pizza topped with spicy pepperoni' },
  { id: 6, name: 'Samosa Starter', price: '£4.50', category: 'Starters', description: 'Crispy spiced vegetable samosas' }
];

const mergeDealTemplatesHelper = (stored: Record<string, any[]>) => {
  if (stored && typeof stored === 'object' && Object.keys(stored).length > 0) {
    return stored;
  }
  return JSON.parse(JSON.stringify(DEFAULT_DEAL_TEMPLATES));
};

const mergeMenuItemsHelper = (stored: any[]) => {
  if (!Array.isArray(stored)) return DEFAULT_MENU_ITEMS;
  const existingNames = new Set(DEFAULT_MENU_ITEMS.map(m => m.name.toLowerCase()));
  const customItems = stored.filter(m => m.name && !existingNames.has(m.name.toLowerCase()));
  return [...customItems, ...DEFAULT_MENU_ITEMS];
};

// --- Dashboard Component ---
function Dashboard({ token, onLogout }: { token: string, onLogout: () => void }) {
  const [users, setUsers] = useState<any[]>([]);
  const [stats, setStats] = useState({ totalUsers: 0 });
  const [roleFilter, setRoleFilter] = useState<'all' | 'customer' | 'shopowner'>('all');
  const [activeTab, setActiveTab] = useState<'merchants' | 'deal-templates' | 'menu-items'>('merchants');

  // Deal Templates state with LocalStorage persistence fallback
  const [dealTemplates, setDealTemplates] = useState<Record<string, any[]>>(() => {
    try {
      const saved = localStorage.getItem('admin_deal_templates');
      return mergeDealTemplatesHelper(saved ? JSON.parse(saved) : {});
    } catch (_) {
      return DEFAULT_DEAL_TEMPLATES;
    }
  });
  const [showAddTemplateModal, setShowAddTemplateModal] = useState(false);
  const [filterRestaurantType, setFilterRestaurantType] = useState<string>('all');
  const [filterCategory, setFilterCategory] = useState<string>('all');
  const [tplRestaurantType, setTplRestaurantType] = useState('Indian / curry');
  const [tplCategory, setTplCategory] = useState('Recommended');
  const [customCategory, setCustomCategory] = useState('');
  const [isCustomCat, setIsCustomCat] = useState(false);
  const [tplTitle, setTplTitle] = useState('');
  const [tplDescription, setTplDescription] = useState('');
  const [tplBuy, setTplBuy] = useState('');
  const [tplGet, setTplGet] = useState('');
  const [tplPrice, setTplPrice] = useState('£12.99');
  const [tplChannel, setTplChannel] = useState('In restaurant only');

  // Menu Items state with LocalStorage persistence fallback
  const [menuItems, setMenuItems] = useState<any[]>(() => {
    try {
      const saved = localStorage.getItem('admin_menu_items');
      return mergeMenuItemsHelper(saved ? JSON.parse(saved) : []);
    } catch (_) {
      return DEFAULT_MENU_ITEMS;
    }
  });
  const [showAddMenuModal, setShowAddMenuModal] = useState(false);
  const [menuName, setMenuName] = useState('');
  const [menuPrice, setMenuPrice] = useState('£9.99');
  const [menuCategory, setMenuCategory] = useState('Curries');
  const [menuDesc, setMenuDesc] = useState('');

  useEffect(() => {
    try {
      if (Object.keys(dealTemplates).length > 0) {
        localStorage.setItem('admin_deal_templates', JSON.stringify(dealTemplates));
      }
    } catch (_) {}
  }, [dealTemplates]);

  useEffect(() => {
    try {
      if (menuItems.length > 0) {
        localStorage.setItem('admin_menu_items', JSON.stringify(menuItems));
      }
    } catch (_) {}
  }, [menuItems]);

  // Modal states for creating shop owner / restaurant
  const [showAddModal, setShowAddModal] = useState(false);
  const [newUsername, setNewUsername] = useState('');
  const [newEmail, setNewEmail] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [newPhone, setNewPhone] = useState('');
  const [shopLocation, setShopLocation] = useState('Lakshmi Towers, Chennai');
  const [shopAddress, setShopAddress] = useState("Director's Colony, Kodambakkam, Chennai, Tamil Nadu");
  const [shopLat, setShopLat] = useState(13.0527);
  const [shopLng, setShopLng] = useState(80.2233);
  const [modalError, setModalError] = useState('');

  // Interactive Web Map & Autocomplete state
  const [showMapModal, setShowMapModal] = useState(false);
  const [mapSearchQuery, setMapSearchQuery] = useState('');
  const [isGeocoding, setIsGeocoding] = useState(false);
  const [searchResults, setSearchResults] = useState<any[]>([]);
  const [suggestions, setSuggestions] = useState<any[]>([]);
  const [showSuggestions, setShowSuggestions] = useState(false);
  const [editingUser, setEditingUser] = useState<any | null>(null);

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

  const presetLocations = [
    { name: 'Lakshmi Towers', address: "Director's Colony, Kodambakkam, Chennai", lat: 13.0527, lng: 80.2233, tag: 'Near You' },
    { name: 'Balt Rewards (Park Rd)', address: '18-20, Park Rd, London, N8 8TD', lat: 51.5833, lng: -0.1167, tag: 'Popular' },
    { name: 'Balt Express (High St)', address: '42 High Street, London, N8 7NX', lat: 51.5890, lng: -0.1120, tag: 'Express' },
    { name: 'Balt Superstore (Broadway)', address: '105 Broadway, Crouch End, London', lat: 51.5780, lng: -0.1240, tag: 'Superstore' },
  ];

  const openEditMapModal = (user: any) => {
    setEditingUser(user);
    setShopLocation(user.location || 'Salem');
    setShopAddress(user.address || `${user.location || 'Salem'}, Verified Location`);
    setShopLat(user.latitude || 13.0527);
    setShopLng(user.longitude || 80.2233);
    setShowMapModal(true);
  };

  const handleConfirmLocationSave = async () => {
    if (editingUser) {
      try {
        const config = { headers: { Authorization: `Bearer ${token}` } };
        await axios.put(`${API_BASE}/admin/users/${editingUser.id}/location`, {
          location: shopLocation,
          address: shopAddress,
          latitude: shopLat,
          longitude: shopLng,
        }, config);

        setUsers(prev => prev.map(u => u.id === editingUser.id ? { ...u, location: shopLocation, address: shopAddress, latitude: shopLat, longitude: shopLng } : u));
        alert(`Location for "${editingUser.username || 'User'}" updated to "${shopLocation}"!`);
      } catch (err) {
        console.error("Failed to update user location", err);
        setUsers(prev => prev.map(u => u.id === editingUser.id ? { ...u, location: shopLocation, address: shopAddress, latitude: shopLat, longitude: shopLng } : u));
      }
      setEditingUser(null);
    }
    setShowMapModal(false);
  };

  const handleMapSearch = async (query: string) => {
    if (!query.trim()) return;
    setIsGeocoding(true);
    try {
      // Fetch geocoded location from OpenStreetMap Nominatim API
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
              tag: item.type ? item.type.toUpperCase() : 'SEARCH RESULT',
            };
          });

          setSearchResults(parsed);
          const top = parsed[0];
          setShopLocation(top.name);
          setShopAddress(top.address);
          setShopLat(top.lat);
          setShopLng(top.lng);
          setIsGeocoding(false);
          return;
        }
      }
    } catch (err) {
      console.error("Geocoding failed:", err);
    }

    // Fallback if search network has no results
    setShopLocation(query.trim());
    setShopAddress(`${query.trim()}, Verified Location`);
    setIsGeocoding(false);
  };

  const fetchData = async () => {
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const [usersRes, statsRes, tplRes, menuRes] = await Promise.all([
        axios.get(`${API_BASE}/admin/users`, config).catch((err) => {
          if (err.response?.status === 401) onLogout();
          return { data: [] };
        }),
        axios.get(`${API_BASE}/admin/dashboard-stats`, config).catch((err) => {
          if (err.response?.status === 401) onLogout();
          return { data: { totalUsers: 0 } };
        }),
        axios.get(`${API_BASE}/deals/templates`).catch(() => ({ data: {} })),
        axios.get(`${API_BASE}/menu/items`).catch(() => ({ data: [] })),
      ]);
      setUsers(usersRes.data);
      setStats({
        totalUsers: statsRes.data?.totalUsers ?? usersRes.data.length
      });
      if (tplRes.data && typeof tplRes.data === 'object') {
        setDealTemplates(tplRes.data);
        try {
          localStorage.setItem('admin_deal_templates', JSON.stringify(tplRes.data));
        } catch (_) {}
      }

      if (menuRes.data && Array.isArray(menuRes.data) && menuRes.data.length > 0) {
        setMenuItems(prev => {
          const existingIds = new Set(menuRes.data.map((m: any) => m.id));
          const localOnly = prev.filter(m => !existingIds.has(m.id));
          return [...menuRes.data, ...localOnly];
        });
      }
    } catch (err) {
      console.error("Failed to fetch data. Is the backend running?", err);
    }
  };

  const handleAddTemplate = async (e: React.FormEvent) => {
    e.preventDefault();
    const catKey = (isCustomCat && customCategory.trim()) ? customCategory.trim() : (tplCategory || 'Recommended');
    const newTpl = {
      id: `tpl_${Date.now()}`,
      restaurantType: tplRestaurantType,
      title: tplTitle || 'New Deal',
      description: tplDescription || 'Special Offer',
      product: tplBuy || 'Main Item',
      price: tplPrice || '£10.00',
      channel: tplChannel || 'In restaurant only',
      buy: tplBuy || 'Main Item',
      get: tplGet || 'Special Offer'
    };

    // Instantly update UI locally
    setDealTemplates(prev => {
      const next = { ...prev };
      if (!next[catKey]) next[catKey] = [];
      next[catKey] = [newTpl, ...next[catKey]];
      return next;
    });

    setShowAddTemplateModal(false);
    setTplTitle('');
    setTplDescription('');
    setTplBuy('');
    setTplGet('');
    setCustomCategory('');
    setIsCustomCat(false);

    // Sync to Backend API
    try {
      const config = { headers: { Authorization: `Bearer ${token || 'admin-token'}` } };
      const payload = {
        category: catKey,
        restaurantType: tplRestaurantType,
        title: newTpl.title,
        description: newTpl.description,
        product: newTpl.product,
        price: newTpl.price,
        channel: newTpl.channel,
        buy: newTpl.buy,
        get: newTpl.get,
      };
      await axios.post(`${API_BASE}/deals/templates`, payload, config).catch(() => {
        return axios.post(`${API_BASE}/admin/deals/templates`, payload, config);
      });
    } catch (err) {
      console.warn("Backend sync failed, template saved in local state:", err);
    }
  };

  const handleDeleteTemplate = async (id: string) => {
    if (!window.confirm('Delete this deal template?')) return;
    setDealTemplates(prev => {
      const next = { ...prev };
      Object.keys(next).forEach(cat => {
        next[cat] = next[cat].filter(t => t.id !== id);
      });
      return next;
    });

    try {
      const config = { headers: { Authorization: `Bearer ${token || 'admin-token'}` } };
      await axios.delete(`${API_BASE}/deals/templates/${id}`, config).catch(() => {
        return axios.delete(`${API_BASE}/admin/deals/templates/${id}`, config);
      });
    } catch (err) {
      console.warn("Backend delete sync error:", err);
    }
  };

  const handleAddMenuItem = async (e: React.FormEvent) => {
    e.preventDefault();
    const newItem = {
      id: Date.now(),
      name: menuName || 'New Item',
      price: menuPrice || '£9.99',
      category: menuCategory || 'Curries',
      description: menuDesc || ''
    };

    // Instantly update UI locally
    setMenuItems(prev => [newItem, ...prev]);

    setShowAddMenuModal(false);
    setMenuName('');
    setMenuDesc('');

    // Sync to Backend API
    try {
      const config = { headers: { Authorization: `Bearer ${token || 'admin-token'}` } };
      const payload = {
        name: newItem.name,
        price: newItem.price,
        category: newItem.category,
        description: newItem.description,
      };
      await axios.post(`${API_BASE}/menu/items`, payload, config).catch(() => {
        return axios.post(`${API_BASE}/admin/menu/items`, payload, config);
      });
    } catch (err) {
      console.warn("Backend sync failed, menu item saved in local state:", err);
    }
  };

  const handleDeleteMenuItem = async (id: number) => {
    if (!window.confirm('Delete this menu item?')) return;
    setMenuItems(prev => prev.filter(m => m.id !== id));

    try {
      const config = { headers: { Authorization: `Bearer ${token || 'admin-token'}` } };
      await axios.delete(`${API_BASE}/menu/items/${id}`, config).catch(() => {
        return axios.delete(`${API_BASE}/admin/menu/items/${id}`, config);
      });
    } catch (err) {
      console.warn("Backend delete sync error:", err);
    }
  };

  useEffect(() => {
    fetchData();
  }, [token]);

  const handleDelete = async (id: number) => {
    if (!window.confirm('Are you sure you want to delete this user?')) return;
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.delete(`${API_BASE}/admin/users/${id}`, config);
      fetchData();
    } catch (err) {
      console.error("Failed to delete user", err);
      alert('Failed to delete user');
    }
  };

  const handleCreateShopOwner = async (e: React.FormEvent) => {
    e.preventDefault();
    setModalError('');
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      await axios.post(`${API_BASE}/admin/create-shopowner`, {
        username: newUsername,
        email: newEmail,
        password: newPassword,
        phoneNumber: newPhone,
        location: shopLocation,
        address: shopAddress,
        latitude: shopLat,
        longitude: shopLng,
      }, config);
      
      setNewUsername('');
      setNewEmail('');
      setNewPassword('');
      setShowAddModal(false);
      fetchData();
    } catch (err: any) {
      if (err.response?.status === 401) {
        setModalError('Session expired. Redirecting to login...');
        setTimeout(() => {
          onLogout();
        }, 1000);
        return;
      }
      setModalError(err.response?.data?.error || 'Failed to create shop owner / restaurant');
    }
  };

  const [tableSearchQuery, setTableSearchQuery] = useState('');

  const getInitials = (name: string) => {
    if (!name) return 'U';
    const parts = name.trim().split(' ');
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return name.substring(0, 2).toUpperCase();
  };

  const getAvatarBg = (user: any) => {
    if (user.role === 'shopowner') {
      return user.id % 2 === 0 ? '#E95325' : '#1E5A50';
    }
    return '#2C3A5A';
  };

  const customersList = users.filter(u => u.role !== 'shopowner');
  const shopOwnersList = users.filter(u => u.role === 'shopowner');

  const filteredUsers = roleFilter === 'customer' 
    ? customersList 
    : roleFilter === 'shopowner' 
      ? shopOwnersList 
      : users;

  const searchedUsers = filteredUsers.filter(u => {
    if (!tableSearchQuery.trim()) return true;
    const q = tableSearchQuery.toLowerCase();
    return (
      (u.username && u.username.toLowerCase().includes(q)) ||
      (u.email && u.email.toLowerCase().includes(q)) ||
      (u.phoneNumber && u.phoneNumber.toLowerCase().includes(q)) ||
      (u.location && u.location.toLowerCase().includes(q))
    );
  });

  return (
    <div className="dashboard-layout">
      <aside className="sidebar">
        <h2>B/alt. Admin</h2>
        <nav style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
          <a 
            href="#" 
            className={activeTab === 'merchants' ? 'active' : ''}
            onClick={(e) => { e.preventDefault(); setActiveTab('merchants'); }}
          >
            <LayoutDashboard size={18} /> Merchant Accounts
          </a>
          <a 
            href="#" 
            className={activeTab === 'deal-templates' ? 'active' : ''}
            onClick={(e) => { e.preventDefault(); setActiveTab('deal-templates'); }}
          >
            <Tag size={18} /> Deal Templates
          </a>
          <a 
            href="#" 
            className={activeTab === 'menu-items' ? 'active' : ''}
            onClick={(e) => { e.preventDefault(); setActiveTab('menu-items'); }}
          >
            <Utensils size={18} /> Shop Menu Items
          </a>
        </nav>
        <button className="logout-btn" onClick={onLogout}><LogOut size={18} /> Logout</button>
      </aside>
      
      <main className="content" style={{ backgroundColor: '#FAFAFC', padding: '32px 40px' }}>
        {activeTab === 'merchants' && (
          <>
            {/* Header Breadcrumb & Title */}
            <div style={{ marginBottom: '24px' }}>
              <div style={{ fontSize: '12px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase', marginBottom: '8px' }}>
                ACCOUNTS &gt; Shop owners &amp; locations
              </div>
              <h1 style={{ fontSize: '32px', fontWeight: '800', color: '#0F172A', margin: 0, fontFamily: 'sans-serif' }}>
                Merchant accounts
              </h1>
              <p style={{ margin: '6px 0 0 0', color: '#64748B', fontSize: '14px' }}>
                Track every shop owner, their login, and where their pin sits on the map.
              </p>
            </div>

            {/* 3 Summary Stat Cards with Colored Circle Accent Badges */}
            <div className="stats-grid" style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '16px', marginBottom: '28px' }}>
              {/* Card 1 */}
              <div style={{ backgroundColor: 'white', padding: '20px 24px', borderRadius: '16px', border: '1px solid #E2E8F0', position: 'relative', overflow: 'hidden', display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
                <div style={{ fontSize: '13px', color: '#334155', fontWeight: '600', display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '12px' }}>
                  <Users size={16} color="#334155" /> Total registered users
                </div>
                <div style={{ fontSize: '28px', fontWeight: '800', color: '#0F172A' }}>{stats.totalUsers}</div>
                <div style={{ position: 'absolute', top: '-14px', right: '-14px', width: '58px', height: '58px', borderRadius: '50%', backgroundColor: '#181829' }} />
              </div>

              {/* Card 2 */}
              <div style={{ backgroundColor: 'white', padding: '20px 24px', borderRadius: '16px', border: '1px solid #E2E8F0', position: 'relative', overflow: 'hidden', display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
                <div style={{ fontSize: '13px', color: '#334155', fontWeight: '600', display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '12px' }}>
                  <Users size={16} color="#334155" /> Customer accounts
                </div>
                <div style={{ fontSize: '28px', fontWeight: '800', color: '#0F172A' }}>{customersList.length}</div>
                <div style={{ position: 'absolute', top: '-14px', right: '-14px', width: '58px', height: '58px', borderRadius: '50%', backgroundColor: '#2D4270' }} />
              </div>

              {/* Card 3 */}
              <div style={{ backgroundColor: 'white', padding: '20px 24px', borderRadius: '16px', border: '1px solid #E2E8F0', position: 'relative', overflow: 'hidden', display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
                <div style={{ fontSize: '13px', color: '#334155', fontWeight: '600', display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '12px' }}>
                  <Store size={16} color="#E95325" /> Shop owners / restaurants
                </div>
                <div style={{ fontSize: '28px', fontWeight: '800', color: '#0F172A' }}>{shopOwnersList.length}</div>
                <div style={{ position: 'absolute', top: '-14px', right: '-14px', width: '58px', height: '58px', borderRadius: '50%', backgroundColor: '#E95325' }} />
              </div>
            </div>

            {/* Filter Tabs Bar + Add Shop Owner Button */}
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
              <div style={{ display: 'flex', gap: '8px' }}>
                <button
                  onClick={() => setRoleFilter('all')}
                  style={{
                    padding: '8px 16px',
                    borderRadius: '20px',
                    border: '1px solid #E2E8F0',
                    backgroundColor: roleFilter === 'all' ? '#0F172A' : 'white',
                    color: roleFilter === 'all' ? 'white' : '#64748B',
                    fontSize: '13px',
                    fontWeight: '600',
                    cursor: 'pointer'
                  }}
                >
                  All users ({users.length})
                </button>
                <button
                  onClick={() => setRoleFilter('customer')}
                  style={{
                    padding: '8px 16px',
                    borderRadius: '20px',
                    border: '1px solid #E2E8F0',
                    backgroundColor: roleFilter === 'customer' ? '#0F172A' : 'white',
                    color: roleFilter === 'customer' ? 'white' : '#64748B',
                    fontSize: '13px',
                    fontWeight: '600',
                    cursor: 'pointer'
                  }}
                >
                  Customers {customersList.length}
                </button>
                <button
                  onClick={() => setRoleFilter('shopowner')}
                  style={{
                    padding: '8px 16px',
                    borderRadius: '20px',
                    border: '1px solid #E2E8F0',
                    backgroundColor: roleFilter === 'shopowner' ? '#0F172A' : 'white',
                    color: roleFilter === 'shopowner' ? 'white' : '#64748B',
                    fontSize: '13px',
                    fontWeight: '600',
                    cursor: 'pointer'
                  }}
                >
                  Shop owners {shopOwnersList.length}
                </button>
              </div>

              <div style={{ display: 'flex', gap: '12px', alignItems: 'center' }}>
                <button
                  onClick={() => setShowAddModal(true)}
                  style={{
                    padding: '9px 18px',
                    backgroundColor: '#E95325',
                    color: 'white',
                    border: 'none',
                    borderRadius: '10px',
                    fontWeight: 'bold',
                    fontSize: '13px',
                    cursor: 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    gap: '6px',
                    boxShadow: '0 2px 6px rgba(233, 83, 37, 0.25)',
                    whiteSpace: 'nowrap'
                  }}
                >
                  <Plus size={16} /> Add Shop Owner
                </button>

                <div style={{ position: 'relative', width: '240px' }}>
                  <Search size={16} color="#94A3B8" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)' }} />
                  <input 
                    type="text" 
                    value={tableSearchQuery} 
                    onChange={(e) => setTableSearchQuery(e.target.value)}
                    placeholder="Search accounts..." 
                    style={{ width: '100%', padding: '9px 14px 9px 36px', borderRadius: '10px', border: '1px solid #E2E8F0', fontSize: '13px', outline: 'none', backgroundColor: 'white', boxSizing: 'border-box' }}
                  />
                </div>
              </div>
            </div>

            {/* High-Fidelity Data Table Container */}
            <div className="table-container" style={{ backgroundColor: 'white', borderRadius: '16px', padding: '24px', border: '1px solid #E2E8F0', boxShadow: '0 1px 3px rgba(0,0,0,0.04)' }}>
              <h2 style={{ fontSize: '16px', fontWeight: '700', marginBottom: '20px', color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px' }}>
                <MapPin size={18} color="#0F172A" />
                {roleFilter === 'customer' ? 'Customer login details' : 'Shop merchant details & map locations'}
              </h2>

              <table style={{ width: '100%', borderCollapse: 'collapse' }}>
                <thead>
                  <tr style={{ backgroundColor: 'white', textAlign: 'left', borderBottom: '1.5px solid #F1F5F9' }}>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase' }}>ACCOUNT</th>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase' }}>EMAIL</th>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase' }}>PHONE</th>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase' }}>ROLE</th>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase' }}>LOCATION</th>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase' }}>JOINED</th>
                    <th style={{ padding: '12px 14px', fontSize: '11px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase', textAlign: 'right' }}>ACTIONS</th>
                  </tr>
                </thead>
                <tbody>
                  {searchedUsers.map((user) => (
                    <tr key={user.id} style={{ borderBottom: '1px solid #F8FAFC' }}>
                      <td style={{ padding: '16px 14px' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                          <div style={{ 
                            width: '36px', 
                            height: '36px', 
                            borderRadius: '50%', 
                            backgroundColor: getAvatarBg(user),
                            color: 'white',
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                            fontSize: '12px',
                            fontWeight: 'bold'
                          }}>
                            {getInitials(user.username)}
                          </div>
                          <div>
                            <div style={{ fontWeight: 'bold', color: '#0F172A', fontSize: '14px' }}>{user.username || 'User'}</div>
                            <div style={{ fontSize: '11px', color: '#94A3B8' }}>ID #{user.id.toString().padStart(4, '0')}</div>
                          </div>
                        </div>
                      </td>
                      <td style={{ padding: '16px 14px', fontSize: '13px', color: '#475569' }}>{user.email || 'N/A'}</td>
                      <td style={{ padding: '16px 14px', fontSize: '13px', color: '#475569' }}>{user.phoneNumber || 'N/A'}</td>
                      <td style={{ padding: '16px 14px' }}>
                        <span style={{ 
                          padding: '4px 10px', 
                          borderRadius: '12px', 
                          fontSize: '12px', 
                          fontWeight: 'bold',
                          backgroundColor: user.role === 'shopowner' ? '#FFEDD5' : '#EFF6FF',
                          color: user.role === 'shopowner' ? '#C2410C' : '#1D4ED8'
                        }}>
                          {user.role === 'shopowner' ? 'Shop owner' : 'user'}
                        </span>
                      </td>
                      <td style={{ padding: '16px 14px', fontSize: '13px', color: '#334155', fontWeight: '500' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '4px' }}>
                          <MapPin size={14} color="#64748B" />
                          {user.location || 'Vadapalani'}
                        </div>
                      </td>
                      <td style={{ padding: '16px 14px', fontSize: '13px', color: '#64748B' }}>
                        {user.created_at ? new Date(user.created_at).toLocaleDateString() : '8/4/2026'}
                      </td>
                      <td style={{ padding: '16px 14px', textAlign: 'right' }}>
                        <div style={{ display: 'flex', gap: '8px', justifyContent: 'flex-end' }}>
                          <button 
                            onClick={() => openEditMapModal(user)}
                            style={{ padding: '6px 14px', backgroundColor: 'white', color: '#0F172A', border: '1px solid #E2E8F0', borderRadius: '8px', cursor: 'pointer', fontSize: '12px', fontWeight: '600', display: 'inline-flex', alignItems: 'center', gap: '6px' }}
                          >
                            <Pencil size={13} color="#475569" /> Edit location
                          </button>
                          <button 
                            onClick={() => handleDelete(user.id)}
                            style={{ padding: '6px 12px', backgroundColor: 'white', color: '#0F172A', border: 'none', cursor: 'pointer', fontSize: '12px', fontWeight: '600', display: 'inline-flex', alignItems: 'center', gap: '5px' }}
                          >
                            <Trash2 size={13} color="#475569" /> Delete
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))}
                  {searchedUsers.length === 0 && (
                    <tr>
                      <td colSpan={7} style={{ textAlign: 'center', padding: '32px', color: '#64748b' }}>No accounts found.</td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </>
        )}

        {/* DEAL TEMPLATES TAB */}
        {activeTab === 'deal-templates' && (
          <div>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '24px' }}>
              <div>
                <div style={{ fontSize: '12px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase', marginBottom: '4px' }}>
                  DEALS &amp; TEMPLATES &gt; MANAGED DEALS
                </div>
                <h1 style={{ fontSize: '32px', fontWeight: '800', color: '#0F172A', margin: 0 }}>
                  Deal Templates Manager
                </h1>
                <p style={{ margin: '4px 0 0 0', color: '#64748B', fontSize: '14px' }}>
                  Add, customize, and publish deal templates directly to the mobile app for all shop owners.
                </p>
              </div>
              <button
                onClick={() => setShowAddTemplateModal(true)}
                style={{ backgroundColor: '#0B6638', color: 'white', border: 'none', padding: '12px 20px', borderRadius: '10px', fontWeight: 'bold', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '8px', boxShadow: '0 2px 6px rgba(11, 102, 56, 0.25)' }}
              >
                <Plus size={18} /> Add New Deal Template
              </button>
            </div>

            {/* Restaurant Type Filter Bar */}
            <div style={{ backgroundColor: 'white', padding: '10px 16px', borderRadius: '12px', border: '1px solid #E2E8F0', marginBottom: '24px', display: 'flex', alignItems: 'center', gap: '10px', overflowX: 'auto', width: '100%', boxSizing: 'border-box' }}>
              <span style={{ fontSize: '12px', fontWeight: 'bold', color: '#475569', display: 'inline-flex', alignItems: 'center', gap: '5px', whiteSpace: 'nowrap', flexShrink: 0 }}>
                <Utensils size={14} color="#0B6638" /> Filter:
              </span>
              <div style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', overflowX: 'auto', flexWrap: 'nowrap', flexShrink: 0 }}>
                {[
                  { key: 'all', label: 'All Types' },
                  { key: 'Indian / curry', label: '🍛 Indian / curry' },
                  { key: 'Smash burger / fast food', label: '🍔 Smash burger' },
                  { key: 'Pizza / Italian', label: '🍕 Pizza / Italian' },
                  { key: 'Chinese / Asian', label: '🥢 Chinese / Asian' },
                  { key: 'Coffee / Bakery / Dessert', label: '☕ Coffee / Bakery' }
                ].map(item => {
                  const isSel = filterRestaurantType === item.key;
                  return (
                    <button
                      key={item.key}
                      onClick={() => setFilterRestaurantType(item.key)}
                      style={{
                        display: 'inline-flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        width: 'auto',
                        minWidth: 'auto',
                        padding: '6px 12px',
                        borderRadius: '20px',
                        border: isSel ? '1.5px solid #0B6638' : '1px solid #CBD5E1',
                        backgroundColor: isSel ? '#0B6638' : '#F8FAFC',
                        color: isSel ? 'white' : '#334155',
                        fontSize: '12px',
                        fontWeight: isSel ? 'bold' : '500',
                        cursor: 'pointer',
                        whiteSpace: 'nowrap',
                        flexShrink: 0,
                        transition: 'all 0.15s ease'
                      }}
                    >
                      {item.label}
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Category Choice Pills Bar */}
            {Object.keys(dealTemplates).length > 0 && (
              <div style={{ backgroundColor: 'white', padding: '12px 20px', borderRadius: '14px', border: '1px solid #E2E8F0', marginBottom: '24px', display: 'flex', alignItems: 'center', gap: '10px', overflowX: 'auto', width: '100%', boxSizing: 'border-box' }}>
                <span style={{ fontSize: '12px', fontWeight: 'bold', color: '#475569', display: 'inline-flex', alignItems: 'center', gap: '5px', whiteSpace: 'nowrap', flexShrink: 0 }}>
                  <Tag size={14} color="#0B6638" /> Category:
                </span>
                <div style={{ display: 'inline-flex', alignItems: 'center', gap: '8px', overflowX: 'auto', flexWrap: 'nowrap', flexShrink: 0 }}>
                  {['all', ...Object.keys(dealTemplates)].map(catKey => {
                    const isSel = filterCategory === catKey;
                    const label = catKey === 'all' ? 'All Categories' : catKey;
                    return (
                      <button
                        key={catKey}
                        onClick={() => setFilterCategory(catKey)}
                        style={{
                          display: 'inline-flex',
                          alignItems: 'center',
                          justifyContent: 'center',
                          gap: '6px',
                          width: 'auto',
                          minWidth: 'auto',
                          padding: '7px 16px',
                          borderRadius: '24px',
                          border: 'none',
                          backgroundColor: isSel ? '#0B6638' : '#F0F4F0',
                          color: isSel ? 'white' : '#1F291F',
                          fontSize: '13px',
                          fontWeight: isSel ? 'bold' : '600',
                          cursor: 'pointer',
                          whiteSpace: 'nowrap',
                          flexShrink: 0,
                          transition: 'all 0.15s ease',
                          boxShadow: isSel ? '0 2px 6px rgba(11, 102, 56, 0.25)' : 'none'
                        }}
                      >
                        {isSel && <Check size={14} color="white" />}
                        {label}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}

            {Object.keys(dealTemplates).length === 0 ? (
              <div style={{ backgroundColor: 'white', borderRadius: '16px', padding: '40px', textAlign: 'center', border: '1px solid #E2E8F0' }}>
                <p style={{ color: '#64748B', fontSize: '15px' }}>No custom deal templates yet. Click "+ Add New Deal Template" above!</p>
              </div>
            ) : (
              Object.entries(dealTemplates).map(([cat, tpls]) => {
                if (filterCategory !== 'all' && filterCategory !== cat) return null;

                const filteredTpls = tpls.filter((tpl: any) => {
                  if (filterRestaurantType === 'all') return true;
                  if (tpl.restaurantType) return tpl.restaurantType === filterRestaurantType;
                  const searchStr = (tpl.title + ' ' + (tpl.buy || tpl.product || '')).toLowerCase();
                  if (filterRestaurantType === 'Indian / curry') return /curry|biryani|naan|thali/i.test(searchStr);
                  if (filterRestaurantType === 'Smash burger / fast food') return /burger|fries/i.test(searchStr);
                  if (filterRestaurantType === 'Pizza / Italian') return /pizza|wings|garlic bread/i.test(searchStr);
                  if (filterRestaurantType === 'Chinese / Asian') return /chinese|wok|noodle|spring roll|dim sum|rice box/i.test(searchStr);
                  if (filterRestaurantType === 'Coffee / Bakery / Dessert') return /coffee|pastry|cake|croissant|latte/i.test(searchStr);
                  return true;
                });

                if (filteredTpls.length === 0) return null;

                return (
                  <div key={cat} style={{ marginBottom: '32px' }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '10px', marginBottom: '16px' }}>
                      <h3 style={{ fontSize: '18px', fontWeight: '800', color: '#0F172A', margin: 0 }}>
                        🏷️ Category: {cat} ({filteredTpls.length})
                      </h3>
                    </div>
                    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))', gap: '16px' }}>
                      {filteredTpls.map((tpl: any) => (
                        <div key={tpl.id} style={{ backgroundColor: 'white', borderRadius: '14px', padding: '18px', border: '1px solid #E2E8F0', boxShadow: '0 2px 8px rgba(0,0,0,0.04)', display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
                          <div>
                            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', marginBottom: '8px' }}>
                              <span style={{ fontSize: '16px', fontWeight: 'bold', color: '#0F172A', wordBreak: 'break-word' }}>{tpl.title}</span>
                              <button
                                onClick={() => handleDeleteTemplate(tpl.id)}
                                style={{
                                  backgroundColor: '#FEE2E2',
                                  color: '#DC2626',
                                  border: 'none',
                                  padding: '8px 24px',
                                  borderRadius: '10px',
                                  cursor: 'pointer',
                                  fontSize: '13px',
                                  fontWeight: 'bold',
                                  flex: '1',
                                  display: 'flex',
                                  alignItems: 'center',
                                  justifyContent: 'center',
                                  minWidth: '140px',
                                  transition: 'all 0.15s ease',
                                }}
                              >
                                Delete
                              </button>
                            </div>
                            <p style={{ fontSize: '13px', color: '#64748B', margin: '0 0 12px 0' }}>{tpl.description}</p>
                            <div style={{ backgroundColor: '#F8FAFC', padding: '10px 12px', borderRadius: '8px', fontSize: '12px', color: '#334155' }}>
                              <div><strong>Buy Item:</strong> {tpl.buy || tpl.product}</div>
                              <div><strong>Get Item:</strong> {tpl.get || 'Special Offer'}</div>
                              <div><strong>Channel:</strong> {tpl.channel}</div>
                              {tpl.restaurantType && (
                                <div style={{ marginTop: '4px', color: '#0B6638', fontWeight: 'bold' }}><strong>Type:</strong> {tpl.restaurantType}</div>
                              )}
                            </div>
                          </div>
                          <div style={{ marginTop: '14px', display: 'flex', justifyContent: 'space-between', alignItems: 'center', paddingTop: '10px', borderTop: '1px solid #F1F5F9' }}>
                            <span style={{ fontSize: '16px', fontWeight: '800', color: '#0B6638' }}>{tpl.price}</span>
                            <span style={{ fontSize: '11px', padding: '3px 9px', borderRadius: '12px', backgroundColor: '#F0FDF4', color: '#166534', fontWeight: 'bold' }}>Active Template</span>
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                );
              })
            )}
          </div>
        )}

        {/* SHOP MENU ITEMS TAB */}
        {activeTab === 'menu-items' && (
          <div>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '24px' }}>
              <div>
                <div style={{ fontSize: '12px', fontWeight: 'bold', color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase', marginBottom: '4px' }}>
                  MENU &amp; PRODUCTS &gt; MASTER CATALOG
                </div>
                <h1 style={{ fontSize: '32px', fontWeight: '800', color: '#0F172A', margin: 0 }}>
                  Shop Menu Items Manager
                </h1>
                <p style={{ margin: '4px 0 0 0', color: '#64748B', fontSize: '14px' }}>
                  Add and manage menu items available across registered restaurants and mobile app deal creation dropdowns.
                </p>
              </div>
              <button
                onClick={() => setShowAddMenuModal(true)}
                style={{ backgroundColor: '#E95325', color: 'white', border: 'none', padding: '12px 20px', borderRadius: '10px', fontWeight: 'bold', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '8px', boxShadow: '0 2px 6px rgba(233, 83, 37, 0.25)' }}
              >
                <Plus size={18} /> Add New Menu Item
              </button>
            </div>

            <div style={{ backgroundColor: 'white', borderRadius: '16px', border: '1px solid #E2E8F0', overflow: 'hidden', boxShadow: '0 1px 3px rgba(0,0,0,0.04)' }}>
              <table style={{ width: '100%', borderCollapse: 'collapse', textAlign: 'left' }}>
                <thead>
                  <tr style={{ backgroundColor: '#F8FAFC', borderBottom: '1px solid #E2E8F0', color: '#475569', fontSize: '11px', textTransform: 'uppercase', letterSpacing: '0.05em' }}>
                    <th style={{ padding: '14px 20px' }}>Item Name</th>
                    <th style={{ padding: '14px 20px' }}>Category</th>
                    <th style={{ padding: '14px 20px' }}>Price</th>
                    <th style={{ padding: '14px 20px' }}>Description</th>
                    <th style={{ padding: '14px 20px', textAlign: 'right' }}>Actions</th>
                  </tr>
                </thead>
                <tbody>
                  {menuItems.length === 0 ? (
                    <tr>
                      <td colSpan={5} style={{ padding: '32px', textAlign: 'center', color: '#64748B' }}>
                        No menu items added yet. Click "+ Add New Menu Item" above!
                      </td>
                    </tr>
                  ) : (
                    menuItems.map((item) => (
                      <tr key={item.id} style={{ borderBottom: '1px solid #F1F5F9' }}>
                        <td style={{ padding: '16px 20px', fontWeight: 'bold', color: '#0F172A' }}>🍲 {item.name}</td>
                        <td style={{ padding: '16px 20px' }}>
                          <span style={{ fontSize: '12px', padding: '4px 10px', borderRadius: '12px', backgroundColor: '#EFF6FF', color: '#1D4ED8', fontWeight: 'bold' }}>
                            {item.category || 'General'}
                          </span>
                        </td>
                        <td style={{ padding: '16px 20px', fontWeight: 'bold', color: '#0B6638' }}>{item.price}</td>
                        <td style={{ padding: '16px 20px', color: '#64748B', fontSize: '13px' }}>{item.description || '-'}</td>
                        <td style={{ padding: '16px 20px', textAlign: 'right' }}>
                          <button
                            onClick={() => handleDeleteMenuItem(item.id)}
                            style={{ backgroundColor: '#FEE2E2', color: '#DC2626', border: 'none', padding: '6px 12px', borderRadius: '6px', cursor: 'pointer', fontWeight: 'bold', fontSize: '12px' }}
                          >
                            Delete
                          </button>
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        )}
      </main>

      {/* --- ADD RESTAURANT / SHOP MODAL WITH INTERACTIVE MAP PICKER --- */}
      {showAddModal && (
        <div className="modal-overlay" style={{ position: 'fixed', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: 'rgba(0,0,0,0.6)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1000 }}>
          <div className="modal-content" style={{ backgroundColor: 'white', padding: '28px', borderRadius: '16px', width: '480px', maxHeight: '90vh', overflowY: 'auto', position: 'relative', boxShadow: '0 20px 25px -5px rgba(0, 0, 0, 0.2)' }}>
            <button 
              onClick={() => setShowAddModal(false)} 
              style={{ 
                position: 'absolute', 
                top: '20px', 
                right: '20px', 
                width: '32px', 
                height: '32px', 
                minWidth: '32px',
                padding: 0, 
                backgroundColor: '#F1F5F9', 
                border: 'none', 
                borderRadius: '50%', 
                cursor: 'pointer', 
                color: '#64748B', 
                display: 'flex', 
                alignItems: 'center', 
                justifyContent: 'center',
                zIndex: 10
              }}
            >
              <X size={18} />
            </button>
            <h3 style={{ margin: '0 0 4px 0', fontSize: '22px', color: '#0F172A', fontWeight: 'bold' }}>Create Shop / Restaurant</h3>
            <p style={{ margin: '0 0 18px 0', fontSize: '13px', color: '#64748b' }}>Choose shop location using interactive map picker</p>
            
            {modalError && <p className="error" style={{ color: '#EF4444', marginBottom: '15px', padding: '10px', backgroundColor: '#FEF2F2', borderRadius: '6px', fontSize: '13px' }}>{modalError}</p>}
            
            <form onSubmit={handleCreateShopOwner}>
              <div className="form-group" style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold', fontSize: '13px' }}>Shop / Restaurant Name</label>
                <input 
                  type="text" 
                  value={newUsername} 
                  onChange={(e) => setNewUsername(e.target.value)} 
                  placeholder="e.g. Balt Express / McDonald's" 
                  required 
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}
                />
              </div>
              <div className="form-group" style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold', fontSize: '13px' }}>Merchant Email Address</label>
                <input 
                  type="email" 
                  value={newEmail} 
                  onChange={(e) => setNewEmail(e.target.value)} 
                  placeholder="owner@baltexpress.com" 
                  required 
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}
                />
              </div>
              <div className="form-group" style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold', fontSize: '13px' }}>Temporary Password</label>
                <input 
                  type="password" 
                  value={newPassword} 
                  onChange={(e) => setNewPassword(e.target.value)} 
                  placeholder="••••••••" 
                  required 
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}
                />
              </div>
              <div className="form-group" style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold', fontSize: '13px' }}>Phone Number</label>
                <input 
                  type="text" 
                  value={newPhone} 
                  onChange={(e) => setNewPhone(e.target.value)} 
                  placeholder="e.g. 044 23 335 5564" 
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}
                />
              </div>

              {/* --- INTERACTIVE SHOP LOCATION MAP SELECTION FIELD --- */}
              <div className="form-group" style={{ marginBottom: '20px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold', fontSize: '13px', color: '#0F172A' }}>Shop Location (Map Picker)</label>
                <div 
                  onClick={() => setShowMapModal(true)}
                  style={{ padding: '14px', borderRadius: '12px', border: '2px solid #E9610B', backgroundColor: '#FFF7ED', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '12px' }}
                >
                  <div style={{ backgroundColor: '#E9610B', width: '38px', height: '38px', borderRadius: '50%', display: 'flex', justifyContent: 'center', alignItems: 'center', color: 'white' }}>
                    📍
                  </div>
                  <div style={{ flex: 1 }}>
                    <div style={{ fontWeight: 'bold', fontSize: '15px', color: '#0F172A', display: 'flex', alignItems: 'center', gap: '8px' }}>
                      {shopLocation}
                      <span style={{ fontSize: '11px', padding: '2px 8px', borderRadius: '8px', backgroundColor: '#FFEDD5', color: '#C2410C', fontWeight: 'bold' }}>Near You</span>
                    </div>
                    <div style={{ fontSize: '12px', color: '#64748B', marginTop: '2px' }}>{shopAddress}</div>
                  </div>
                  <span style={{ color: '#E9610B', fontWeight: 'bold', fontSize: '13px' }}>Edit Pin Map 📍</span>
                </div>
              </div>

              <button type="submit" style={{ width: '100%', padding: '12px', backgroundColor: '#E9610B', color: 'white', border: 'none', borderRadius: '8px', fontSize: '16px', fontWeight: 'bold', cursor: 'pointer' }}>
                Register & Create Shop
              </button>
            </form>
          </div>
        </div>
      )}

      {/* --- INTERACTIVE MAP LOCATION PICKER MODAL --- */}
      {showMapModal && (
        <div className="modal-overlay" style={{ position: 'fixed', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: 'rgba(0,0,0,0.7)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1100 }}>
          <div className="modal-content" style={{ backgroundColor: 'white', padding: '24px', borderRadius: '16px', width: '580px', maxHeight: '92vh', overflowY: 'auto', position: 'relative' }}>
            <button 
              onClick={() => setShowMapModal(false)} 
              style={{ 
                position: 'absolute', 
                top: '20px', 
                right: '20px', 
                width: '32px', 
                height: '32px', 
                minWidth: '32px',
                padding: 0, 
                backgroundColor: '#F1F5F9', 
                border: 'none', 
                borderRadius: '50%', 
                cursor: 'pointer', 
                color: '#64748B', 
                display: 'flex', 
                alignItems: 'center', 
                justifyContent: 'center',
                zIndex: 10
              }}
            >
              <X size={18} />
            </button>
            
            <h3 style={{ margin: '0 0 6px 0', fontSize: '20px', fontWeight: 'bold', color: '#0F172A' }}>
              {editingUser ? `Edit Location for "${editingUser.username || 'Shop'}"` : 'Select Shop Location on Map'}
            </h3>
            <p style={{ margin: '0 0 16px 0', fontSize: '13px', color: '#64748b' }}>Pick location pin or search store city address (e.g. Salem, Chennai, London)</p>

            {/* Search Bar with Live Instant Autocomplete Dropdown */}
            <form onSubmit={(e) => { e.preventDefault(); handleMapSearch(mapSearchQuery); setShowSuggestions(false); }} style={{ display: 'grid', gridTemplateColumns: '1fr 140px', gap: '10px', marginBottom: '16px', width: '100%', position: 'relative' }}>
              <div style={{ position: 'relative', width: '100%' }}>
                <input 
                  type="text" 
                  value={mapSearchQuery} 
                  onChange={(e) => handleSearchInputChange(e.target.value)}
                  onFocus={() => { if (suggestions.length > 0) setShowSuggestions(true); }}
                  placeholder="Type location (e.g. Salem, Chennai, London)..." 
                  style={{ width: '100%', height: '42px', padding: '0 14px', borderRadius: '8px', border: '1.5px solid #CBD5E1', fontSize: '14px', boxSizing: 'border-box', outline: 'none' }}
                />

                {/* Instant Floating Autocomplete Dropdown Menu */}
                {showSuggestions && suggestions.length > 0 && (
                  <div 
                    style={{
                      position: 'absolute',
                      top: '46px',
                      left: 0,
                      right: 0,
                      backgroundColor: 'white',
                      borderRadius: '10px',
                      boxShadow: '0 10px 25px rgba(0,0,0,0.2)',
                      border: '1px solid #CBD5E1',
                      maxHeight: '230px',
                      overflowY: 'auto',
                      zIndex: 2000,
                      padding: '4px 0'
                    }}
                  >
                    {suggestions.map((item, idx) => (
                      <div
                        key={idx}
                        onClick={() => {
                          setShopLocation(item.name);
                          setShopAddress(item.address);
                          setShopLat(item.lat);
                          setShopLng(item.lng);
                          setMapSearchQuery(item.name);
                          setShowSuggestions(false);
                        }}
                        style={{
                          padding: '10px 14px',
                          borderBottom: idx < suggestions.length - 1 ? '1px solid #F1F5F9' : 'none',
                          cursor: 'pointer',
                          display: 'flex',
                          alignItems: 'center',
                          justifyContent: 'space-between',
                          backgroundColor: 'white'
                        }}
                        onMouseEnter={(e) => (e.currentTarget.style.backgroundColor = '#FFF7ED')}
                        onMouseLeave={(e) => (e.currentTarget.style.backgroundColor = 'white')}
                      >
                        <div style={{ flex: 1, overflow: 'hidden' }}>
                          <div style={{ fontWeight: 'bold', fontSize: '14px', color: '#0F172A' }}>
                            📍 {item.name}
                          </div>
                          <div style={{ fontSize: '12px', color: '#64748B', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                            {item.address}
                          </div>
                        </div>
                        <span style={{ fontSize: '10px', padding: '2px 6px', borderRadius: '4px', backgroundColor: '#FFEDD5', color: '#C2410C', fontWeight: 'bold', marginLeft: '8px' }}>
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
                style={{ width: '100%', height: '42px', backgroundColor: '#E9610B', color: 'white', border: 'none', borderRadius: '8px', fontWeight: 'bold', cursor: 'pointer', fontSize: '14px' }}
              >
                {isGeocoding ? 'Searching...' : 'Search'}
              </button>
            </form>

            {/* Search Results List (if query searched) */}
            {searchResults.length > 0 && (
              <div style={{ marginBottom: '14px', display: 'flex', flexDirection: 'column', gap: '6px' }}>
                <div style={{ fontSize: '12px', fontWeight: 'bold', color: '#E9610B' }}>SEARCH RESULTS</div>
                {searchResults.map((res, idx) => (
                  <div 
                    key={idx}
                    onClick={() => {
                      setShopLocation(res.name);
                      setShopAddress(res.address);
                      setShopLat(res.lat);
                      setShopLng(res.lng);
                    }}
                    style={{
                      padding: '10px 12px',
                      borderRadius: '8px',
                      border: shopLocation === res.name ? '2px solid #E9610B' : '1px solid #E2E8F0',
                      backgroundColor: shopLocation === res.name ? '#FFF7ED' : '#F8FAFC',
                      cursor: 'pointer',
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center'
                    }}
                  >
                    <div>
                      <div style={{ fontWeight: 'bold', fontSize: '14px', color: '#0F172A' }}>📍 {res.name}</div>
                      <div style={{ fontSize: '12px', color: '#64748B' }}>{res.address}</div>
                    </div>
                    <span style={{ fontSize: '11px', padding: '2px 6px', borderRadius: '4px', backgroundColor: '#FFEDD5', color: '#C2410C', fontWeight: 'bold' }}>
                      {res.tag}
                    </span>
                  </div>
                ))}
              </div>
            )}

            {/* Interactive OpenStreetMap Embed Canvas with Marker Pin & Green Circle */}
            <div style={{ position: 'relative', width: '100%', height: '260px', borderRadius: '12px', overflow: 'hidden', marginBottom: '16px', border: '2px solid #CBD5E1', backgroundColor: '#F1F5F9' }}>
              <iframe
                title="Interactive Shop Map"
                width="100%"
                height="100%"
                style={{ border: 0 }}
                src={`https://www.openstreetmap.org/export/embed.html?bbox=${shopLng - 0.03}%2C${shopLat - 0.03}%2C${shopLng + 0.03}%2C${shopLat + 0.03}&layer=mapnik&marker=${shopLat}%2C${shopLng}`}
              />

              {/* Green Radius Coverage Zone Overlay */}
              <div style={{ position: 'absolute', top: '50%', left: '50%', transform: 'translate(-50%, -50%)', width: '140px', height: '140px', borderRadius: '50%', backgroundColor: 'rgba(76, 175, 80, 0.22)', border: '2px solid #4CAF50', pointerEvents: 'none' }} />

              {/* Selected Location Pill Badge */}
              <div style={{ position: 'absolute', bottom: '10px', left: '10px', padding: '6px 12px', borderRadius: '20px', backgroundColor: 'rgba(15, 23, 42, 0.88)', color: 'white', fontSize: '12px', fontWeight: 'bold', display: 'flex', alignItems: 'center', gap: '6px' }}>
                📍 {shopLocation} ({shopLat.toFixed(4)}, {shopLng.toFixed(4)})
              </div>
            </div>

            {/* Popular Preset Store Locations */}
            <h4 style={{ margin: '0 0 10px 0', fontSize: '13px', color: '#475569', fontWeight: 'bold' }}>POPULAR PRESET STORE LOCATIONS</h4>
            <div style={{ display: 'flex', flexDirection: 'column', gap: '8px', marginBottom: '20px' }}>
              {presetLocations.map((item, idx) => (
                <div 
                  key={idx}
                  onClick={() => {
                    setShopLocation(item.name);
                    setShopAddress(item.address);
                    setShopLat(item.lat);
                    setShopLng(item.lng);
                  }}
                  style={{
                    padding: '10px 14px',
                    borderRadius: '10px',
                    border: shopLocation === item.name ? '2px solid #E9610B' : '1px solid #E2E8F0',
                    backgroundColor: shopLocation === item.name ? '#FFF7ED' : 'white',
                    cursor: 'pointer',
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center'
                  }}
                >
                  <div>
                    <div style={{ fontWeight: 'bold', fontSize: '14px', color: '#0F172A' }}>📍 {item.name}</div>
                    <div style={{ fontSize: '12px', color: '#64748B' }}>{item.address}</div>
                  </div>
                  <span style={{ fontSize: '11px', padding: '2px 8px', borderRadius: '6px', backgroundColor: shopLocation === item.name ? '#FFEDD5' : '#F1F5F9', color: shopLocation === item.name ? '#C2410C' : '#64748B', fontWeight: 'bold' }}>
                    {item.tag}
                  </span>
                </div>
              ))}
            </div>

            <button 
              type="button" 
              onClick={handleConfirmLocationSave}
              style={{ width: '100%', padding: '12px', backgroundColor: '#0F172A', color: 'white', border: 'none', borderRadius: '8px', fontSize: '15px', fontWeight: 'bold', cursor: 'pointer' }}
            >
              {editingUser ? `Save Location for "${editingUser.username || 'User'}" 📍` : 'Confirm Shop Location'}
            </button>
          </div>
        </div>
      )}

      {/* ADD DEAL TEMPLATE MODAL */}
      {showAddTemplateModal && (
        <div style={{ position: 'fixed', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: 'rgba(0,0,0,0.6)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1000 }}>
          <div style={{ backgroundColor: 'white', padding: '28px', borderRadius: '16px', width: '480px', position: 'relative', boxShadow: '0 20px 25px -5px rgba(0, 0, 0, 0.2)' }}>
            <button onClick={() => setShowAddTemplateModal(false)} style={{ position: 'absolute', top: '20px', right: '20px', backgroundColor: '#F1F5F9', border: 'none', borderRadius: '50%', width: '32px', height: '32px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <X size={18} color="#64748B" />
            </button>
            <h3 style={{ margin: '0 0 16px 0', fontSize: '20px', fontWeight: 'bold', color: '#0F172A' }}>🏷️ Add New Deal Template</h3>
            <form onSubmit={handleAddTemplate}>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Restaurant Type</label>
                <select 
                  value={tplRestaurantType} 
                  onChange={(e) => setTplRestaurantType(e.target.value)} 
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}
                >
                  <option value="Indian / curry">Indian / curry</option>
                  <option value="Smash burger / fast food">Smash burger / fast food</option>
                  <option value="Pizza / Italian">Pizza / Italian</option>
                  <option value="Chinese / Asian">Chinese / Asian</option>
                  <option value="Coffee / Bakery / Dessert">Coffee / Bakery / Dessert</option>
                </select>
              </div>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Category</label>
                <select 
                  value={isCustomCat ? '__custom__' : tplCategory} 
                  onChange={(e) => {
                    if (e.target.value === '__custom__') {
                      setIsCustomCat(true);
                      setCustomCategory('');
                    } else {
                      setIsCustomCat(false);
                      setTplCategory(e.target.value);
                    }
                  }} 
                  style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}
                >
                  {Array.from(new Set([
                    'Recommended',
                    'Meal deals',
                    'Buy more, save more',
                    'Free extras',
                    'Quiet-time offers',
                    ...Object.keys(dealTemplates)
                  ])).map(cat => (
                    <option key={cat} value={cat}>{cat}</option>
                  ))}
                  <option value="__custom__">➕ + Add New Custom Category...</option>
                </select>

                {isCustomCat && (
                  <input
                    type="text"
                    value={customCategory}
                    onChange={(e) => setCustomCategory(e.target.value)}
                    placeholder="Enter new category name (e.g. Weekend Deals)"
                    required
                    style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1.5px solid #0B6638', fontSize: '14px', marginTop: '8px', boxSizing: 'border-box' }}
                  />
                )}
              </div>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Template Title</label>
                <input type="text" value={tplTitle} onChange={(e) => setTplTitle(e.target.value)} placeholder="e.g. Curry, Rice & Naan Deal" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
              </div>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Description</label>
                <input type="text" value={tplDescription} onChange={(e) => setTplDescription(e.target.value)} placeholder="e.g. Complete single meal" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Buy Product</label>
                  <input type="text" value={tplBuy} onChange={(e) => setTplBuy(e.target.value)} placeholder="e.g. Chicken Tikka" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Get Product</label>
                  <input type="text" value={tplGet} onChange={(e) => setTplGet(e.target.value)} placeholder="e.g. Rice & Naan" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px', marginBottom: '20px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Price</label>
                  <input type="text" value={tplPrice} onChange={(e) => setTplPrice(e.target.value)} placeholder="£13.99" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Available Through</label>
                  <select value={tplChannel} onChange={(e) => setTplChannel(e.target.value)} style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }}>
                    <option value="In restaurant only">In restaurant only</option>
                    <option value="Delivery & Takeaway">Delivery & Takeaway</option>
                    <option value="App, delivery & collection">App, delivery & collection</option>
                    <option value="In restaurant & Takeaway">In restaurant & Takeaway</option>
                  </select>
                </div>
              </div>
              <button type="submit" style={{ width: '100%', padding: '12px', backgroundColor: '#0B6638', color: 'white', border: 'none', borderRadius: '8px', fontSize: '15px', fontWeight: 'bold', cursor: 'pointer' }}>
                Publish Deal Template 🚀
              </button>
            </form>
          </div>
        </div>
      )}

      {/* ADD MENU ITEM MODAL */}
      {showAddMenuModal && (
        <div style={{ position: 'fixed', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: 'rgba(0,0,0,0.6)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1000 }}>
          <div style={{ backgroundColor: 'white', padding: '28px', borderRadius: '16px', width: '440px', position: 'relative', boxShadow: '0 20px 25px -5px rgba(0, 0, 0, 0.2)' }}>
            <button onClick={() => setShowAddMenuModal(false)} style={{ position: 'absolute', top: '20px', right: '20px', backgroundColor: '#F1F5F9', border: 'none', borderRadius: '50%', width: '32px', height: '32px', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <X size={18} color="#64748B" />
            </button>
            <h3 style={{ margin: '0 0 16px 0', fontSize: '20px', fontWeight: 'bold', color: '#0F172A' }}>🍲 Add New Shop Menu Item</h3>
            <form onSubmit={handleAddMenuItem}>
              <div style={{ marginBottom: '14px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Item Name</label>
                <input type="text" value={menuName} onChange={(e) => setMenuName(e.target.value)} placeholder="e.g. Chicken Tikka Masala" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px', marginBottom: '14px' }}>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Category</label>
                  <input type="text" value={menuCategory} onChange={(e) => setMenuCategory(e.target.value)} placeholder="e.g. Curries" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
                <div>
                  <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Price</label>
                  <input type="text" value={menuPrice} onChange={(e) => setMenuPrice(e.target.value)} placeholder="£12.99" required style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
                </div>
              </div>
              <div style={{ marginBottom: '20px' }}>
                <label style={{ display: 'block', fontSize: '13px', fontWeight: 'bold', color: '#475569', marginBottom: '6px' }}>Description</label>
                <input type="text" value={menuDesc} onChange={(e) => setMenuDesc(e.target.value)} placeholder="e.g. Creamy tikka masala with spiced chicken" style={{ width: '100%', padding: '10px 12px', borderRadius: '8px', border: '1px solid #CBD5E1', fontSize: '14px' }} />
              </div>
              <button type="submit" style={{ width: '100%', padding: '12px', backgroundColor: '#E95325', color: 'white', border: 'none', borderRadius: '8px', fontSize: '15px', fontWeight: 'bold', cursor: 'pointer' }}>
                Save Menu Item 🍲
              </button>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}

// --- Main App ---
function App() {
  const [token, setToken] = useState<string | null>(localStorage.getItem('adminToken'));

  const handleLogin = (newToken: string) => {
    localStorage.setItem('adminToken', newToken);
    setToken(newToken);
  };

  const handleLogout = () => {
    localStorage.removeItem('adminToken');
    setToken(null);
  };

  useEffect(() => {
    const interceptor = axios.interceptors.response.use(
      (response) => response,
      (error) => {
        if (error.response?.status === 401 && 
           (error.response?.data?.error === 'Invalid or expired token' || 
            error.response?.data?.error === 'No token provided' ||
            error.response?.data?.error === 'Admin access required')) {
          localStorage.removeItem('adminToken');
          setToken(null);
        }
        return Promise.reject(error);
      }
    );
    return () => {
      axios.interceptors.response.eject(interceptor);
    };
  }, []);

  return (
    <BrowserRouter>
      <Routes>
        <Route 
          path="/login" 
          element={!token ? <Login onLogin={handleLogin} /> : <Navigate to="/" />} 
        />
        <Route 
          path="/" 
          element={token ? <Dashboard token={token} onLogout={handleLogout} /> : <Navigate to="/login" />} 
        />
      </Routes>
    </BrowserRouter>
  );
}

export default App;
