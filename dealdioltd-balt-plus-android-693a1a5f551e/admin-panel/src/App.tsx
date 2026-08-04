import { useState, useEffect } from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import axios from 'axios';
import { Users, LayoutDashboard, LogOut, Plus, X } from 'lucide-react';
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

// --- Dashboard Component ---
function Dashboard({ token, onLogout }: { token: string, onLogout: () => void }) {
  const [users, setUsers] = useState<any[]>([]);
  const [stats, setStats] = useState({ totalUsers: 0 });
  const [activeTab, setActiveTab] = useState('dashboard');
  
  // Modal states for creating shop owner
  const [showAddModal, setShowAddModal] = useState(false);
  const [newUsername, setNewUsername] = useState('');
  const [newEmail, setNewEmail] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [newPhone, setNewPhone] = useState('');
  const [modalError, setModalError] = useState('');

  const fetchData = async () => {
    try {
      const config = { headers: { Authorization: `Bearer ${token}` } };
      const [usersRes, statsRes] = await Promise.all([
        axios.get(`${API_BASE}/admin/users`, config),
        axios.get(`${API_BASE}/admin/dashboard-stats`, config)
      ]);
      setUsers(usersRes.data);
      setStats({
        totalUsers: statsRes.data?.totalUsers ?? usersRes.data.length
      });
    } catch (err) {
      console.error("Failed to fetch data. Is the backend running?", err);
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
      fetchData(); // Refresh list after deletion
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
        phoneNumber: newPhone
      }, config);
      
      // Reset form & close modal
      setNewUsername('');
      setNewEmail('');
      setNewPassword('');
      setShowAddModal(false);
      // Refresh user lists
      fetchData();
    } catch (err: any) {
      setModalError(err.response?.data?.error || 'Failed to create restaurant');
    }
  };

  return (
    <div className="dashboard-layout">
      <aside className="sidebar">
        <h2>B/alt. Admin</h2>
        <nav>
          <a href="#" className={activeTab === 'dashboard' ? 'active' : ''} onClick={() => setActiveTab('dashboard')}>
            <LayoutDashboard size={18} /> Dashboard
          </a>
          <a href="#" className={activeTab === 'users' ? 'active' : ''} onClick={() => setActiveTab('users')}>
            <Users size={18} /> Users
          </a>
        </nav>
        <button className="logout-btn" onClick={onLogout}><LogOut size={18} /> Logout</button>
      </aside>
      
      <main className="content">
        <header style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h1>{activeTab === 'dashboard' ? 'Dashboard Overview' : 'User Management'}</h1>
          <button className="add-shopowner-btn" onClick={() => setShowAddModal(true)} style={{ display: 'flex', alignItems: 'center', gap: '8px', padding: '10px 16px', backgroundColor: '#E9610B', color: 'white', border: 'none', borderRadius: '8px', cursor: 'pointer', fontWeight: 'bold' }}>
            <Plus size={18} /> Add Restaurant
          </button>
        </header>
        
        <div className="stats-grid">
          <div className="stat-card">
            <h3>Total Users</h3>
            <p className="stat-value">{stats.totalUsers}</p>
          </div>
        </div>

        <div className="table-container">
          <h2>Registered Users</h2>
          <table>
            <thead>
              <tr>
                <th>ID</th>
                <th>Username</th>
                <th>Email</th>
                <th>Phone Number</th>
                <th>Role</th>
                <th>Joined</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {users.map(user => (
                <tr key={user.id}>
                  <td>{user.id}</td>
                  <td>{user.username || 'N/A'}</td>
                  <td>{user.email || 'N/A'}</td>
                  <td>{user.phoneNumber || 'N/A'}</td>
                  <td style={{ fontWeight: 'bold', color: user.role === 'shopowner' ? '#E9610B' : 'inherit' }}>
                    {user.role === 'shopowner' ? 'restaurant' : (user.role || 'N/A')}
                  </td>
                  <td>{user.created_at ? new Date(user.created_at).toLocaleDateString() : 'N/A'}</td>
                  <td>
                    <button 
                      onClick={() => handleDelete(user.id)}
                      className="delete-btn"
                      title="Delete User"
                    >
                      Delete
                    </button>
                  </td>
                </tr>
              ))}
              {users.length === 0 && (
                <tr>
                  <td colSpan={7} style={{textAlign: 'center'}}>No users found.</td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </main>

      {/* Add Restaurant Modal */}
      {showAddModal && (
        <div className="modal-overlay" style={{ position: 'fixed', top: 0, left: 0, width: '100%', height: '100%', backgroundColor: 'rgba(0,0,0,0.5)', display: 'flex', justifyContent: 'center', alignItems: 'center', zIndex: 1000 }}>
          <div className="modal-content" style={{ backgroundColor: 'white', padding: '30px', borderRadius: '12px', width: '400px', position: 'relative' }}>
            <button onClick={() => setShowAddModal(false)} style={{ position: 'absolute', top: '16px', right: '16px', background: 'none', border: 'none', cursor: 'pointer', color: '#666' }}>
              <X size={20} />
            </button>
            <h3 style={{ margin: '0 0 20px 0', fontSize: '20px', color: '#333' }}>Create Restaurant</h3>
            {modalError && <p className="error" style={{ color: 'red', marginBottom: '15px' }}>{modalError}</p>}
            <form onSubmit={handleCreateShopOwner}>
              <div className="form-group" style={{ marginBottom: '15px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold' }}>Restaurant Name</label>
                <input 
                  type="text" 
                  value={newUsername} 
                  onChange={(e) => setNewUsername(e.target.value)} 
                  placeholder="e.g. McDonald's / John Doe" 
                  required 
                  style={{ width: '100%', padding: '10px', borderRadius: '6px', border: '1px solid #ccc' }}
                />
              </div>
              <div className="form-group" style={{ marginBottom: '15px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold' }}>Email Address</label>
                <input 
                  type="email" 
                  value={newEmail} 
                  onChange={(e) => setNewEmail(e.target.value)} 
                  placeholder="owner@mcdonalds.com" 
                  required 
                  style={{ width: '100%', padding: '10px', borderRadius: '6px', border: '1px solid #ccc' }}
                />
              </div>
              <div className="form-group" style={{ marginBottom: '15px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold' }}>Temporary Password</label>
                <input 
                  type="password" 
                  value={newPassword} 
                  onChange={(e) => setNewPassword(e.target.value)} 
                  placeholder="••••••••" 
                  required 
                  style={{ width: '100%', padding: '10px', borderRadius: '6px', border: '1px solid #ccc' }}
                />
              </div>
              <div className="form-group" style={{ marginBottom: '20px' }}>
                <label style={{ display: 'block', marginBottom: '6px', fontWeight: 'bold' }}>Phone Number</label>
                <input 
                  type="text" 
                  value={newPhone} 
                  onChange={(e) => setNewPhone(e.target.value)} 
                  placeholder="e.g. 044 23 335 5564" 
                  style={{ width: '100%', padding: '10px', borderRadius: '6px', border: '1px solid #ccc' }}
                />
              </div>
              <button type="submit" style={{ width: '100%', padding: '12px', backgroundColor: '#E9610B', color: 'white', border: 'none', borderRadius: '6px', fontSize: '16px', fontWeight: 'bold', cursor: 'pointer' }}>
                Create Account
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
