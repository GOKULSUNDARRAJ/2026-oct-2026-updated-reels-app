import React, { useState, useEffect } from 'react';
import { Clock, Copy, Check, Edit3, List } from 'lucide-react';

export const DAYS_OF_WEEK = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday'
];

export interface DaySchedule {
  day: string;
  isOpen: boolean;
  openTime: string;
  closeTime: string;
}

export function parseOpeningHoursToSchedule(raw?: string): DaySchedule[] {
  const defaultSchedule: DaySchedule[] = [
    { day: 'Monday', isOpen: true, openTime: '10:00 AM', closeTime: '12:00 AM' },
    { day: 'Tuesday', isOpen: true, openTime: '11:00 AM', closeTime: '9:00 PM' },
    { day: 'Wednesday', isOpen: true, openTime: '10:00 AM', closeTime: '10:00 PM' },
    { day: 'Thursday', isOpen: true, openTime: '10:00 AM', closeTime: '10:00 PM' },
    { day: 'Friday', isOpen: true, openTime: '10:00 AM', closeTime: '11:00 PM' },
    { day: 'Saturday', isOpen: true, openTime: '9:00 AM', closeTime: '11:00 PM' },
    { day: 'Sunday', isOpen: false, openTime: '10:00 AM', closeTime: '11:00 PM' }
  ];

  if (!raw || !raw.trim()) return defaultSchedule;

  // JSON format check
  if (raw.trim().startsWith('{') && raw.trim().endsWith('}')) {
    try {
      const parsed = JSON.parse(raw);
      return DAYS_OF_WEEK.map(day => {
        const val = parsed[day] || parsed[day.toLowerCase()] || '';
        const isClosed = !val || val.toLowerCase().includes('closed');
        if (isClosed) {
          return { day, isOpen: false, openTime: '10:00 AM', closeTime: '11:00 PM' };
        }
        const parts = val.split(/[–\-—]/).map((s: string) => s.trim());
        return {
          day,
          isOpen: true,
          openTime: parts[0] || '10:00 AM',
          closeTime: parts[1] || '11:00 PM'
        };
      });
    } catch (_) {}
  }

  // Multi-line or inline multi-day check (e.g. Monday: 10:00 AM – 12:00 AM Tuesday: 11:00 AM – 9:00 PM)
  const normalizedRaw = raw.replace(/\s+(?=(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\s*[:\-])/gi, '\n');
  const lines = normalizedRaw.split(/\r?\n/).map(l => l.trim()).filter(Boolean);
  const dayMap: { [key: string]: { isOpen: boolean; openTime: string; closeTime: string } } = {};

  for (const line of lines) {
    for (const day of DAYS_OF_WEEK) {
      const regex = new RegExp(`^${day}[:\\-\\s]+(.*)$`, 'i');
      const match = line.match(regex);
      if (match) {
        const timePart = match[1].trim();
        if (timePart.toLowerCase().includes('closed')) {
          dayMap[day] = { isOpen: false, openTime: '10:00 AM', closeTime: '11:00 PM' };
        } else {
          const parts = timePart.split(/[–\-—]/).map(s => s.trim());
          dayMap[day] = {
            isOpen: true,
            openTime: parts[0] || '10:00 AM',
            closeTime: parts[1] || '11:00 PM'
          };
        }
        break;
      }
    }
  }

  if (Object.keys(dayMap).length > 0) {
    return DAYS_OF_WEEK.map(day => {
      if (dayMap[day]) {
        return { day, ...dayMap[day] };
      }
      return { day, isOpen: false, openTime: '10:00 AM', closeTime: '11:00 PM' };
    });
  }

  // Single-line legacy format check (e.g. "Mon - Sun: 10:00 AM - 11:00 PM")
  let timeStr = raw.trim();
  const colonIdx = timeStr.indexOf(':');
  if (colonIdx > 0 && colonIdx < 15 && timeStr.toLowerCase().includes('mon')) {
    timeStr = timeStr.substring(colonIdx + 1).trim();
  }
  const parts = timeStr.split(/[–\-—]/).map(s => s.trim());
  const openT = parts[0] || '10:00 AM';
  const closeT = parts[1] || '11:00 PM';
  const isClosed = timeStr.toLowerCase().includes('closed');

  return DAYS_OF_WEEK.map(day => ({
    day,
    isOpen: !isClosed,
    openTime: openT,
    closeTime: closeT
  }));
}

export function formatScheduleToString(schedule: DaySchedule[]): string {
  return schedule
    .map(s => {
      if (!s.isOpen) {
        return `${s.day}: Closed`;
      }
      return `${s.day}: ${s.openTime} – ${s.closeTime}`;
    })
    .join('\n');
}

interface WeeklyHoursEditorProps {
  value: string;
  onChange: (formatted: string) => void;
}

export const WeeklyHoursEditor: React.FC<WeeklyHoursEditorProps> = ({ value, onChange }) => {
  const [schedule, setSchedule] = useState<DaySchedule[]>(() => parseOpeningHoursToSchedule(value));
  const [isTextMode, setIsTextMode] = useState(false);
  const [rawText, setRawText] = useState(value || formatScheduleToString(parseOpeningHoursToSchedule(value)));
  const [copiedDay, setCopiedDay] = useState<string | null>(null);

  // Sync internal state when prop changes externally (e.g. modal opens with new merchant)
  useEffect(() => {
    if (value !== undefined) {
      const parsed = parseOpeningHoursToSchedule(value);
      setSchedule(parsed);
      setRawText(value || formatScheduleToString(parsed));
    }
  }, [value]);

  const updateSchedule = (newSched: DaySchedule[]) => {
    setSchedule(newSched);
    const formatted = formatScheduleToString(newSched);
    setRawText(formatted);
    onChange(formatted);
  };

  const handleToggleDay = (index: number) => {
    const updated = [...schedule];
    updated[index] = {
      ...updated[index],
      isOpen: !updated[index].isOpen
    };
    updateSchedule(updated);
  };

  const handleTimeChange = (index: number, field: 'openTime' | 'closeTime', val: string) => {
    const updated = [...schedule];
    updated[index] = {
      ...updated[index],
      [field]: val
    };
    updateSchedule(updated);
  };

  const handleCopyDayToRest = (sourceIndex: number) => {
    const source = schedule[sourceIndex];
    const updated = schedule.map((item, idx) => {
      if (idx === sourceIndex) return item;
      return {
        ...item,
        isOpen: source.isOpen,
        openTime: source.openTime,
        closeTime: source.closeTime
      };
    });
    updateSchedule(updated);
    setCopiedDay(source.day);
    setTimeout(() => setCopiedDay(null), 1500);
  };

  const applyCustomPreset = () => {
    const preset: DaySchedule[] = [
      { day: 'Monday', isOpen: true, openTime: '10:00 AM', closeTime: '12:00 AM' },
      { day: 'Tuesday', isOpen: true, openTime: '11:00 AM', closeTime: '9:00 PM' },
      { day: 'Wednesday', isOpen: true, openTime: '10:00 AM', closeTime: '10:00 PM' },
      { day: 'Thursday', isOpen: true, openTime: '10:00 AM', closeTime: '10:00 PM' },
      { day: 'Friday', isOpen: true, openTime: '10:00 AM', closeTime: '11:00 PM' },
      { day: 'Saturday', isOpen: true, openTime: '9:00 AM', closeTime: '11:00 PM' },
      { day: 'Sunday', isOpen: false, openTime: '10:00 AM', closeTime: '11:00 PM' }
    ];
    updateSchedule(preset);
  };

  const applyStandardAll = () => {
    const preset: DaySchedule[] = DAYS_OF_WEEK.map(day => ({
      day,
      isOpen: true,
      openTime: '10:00 AM',
      closeTime: '11:00 PM'
    }));
    updateSchedule(preset);
  };

  const handleRawTextChange = (e: React.ChangeEvent<HTMLTextAreaElement>) => {
    const text = e.target.value;
    setRawText(text);
    onChange(text);
    const parsed = parseOpeningHoursToSchedule(text);
    setSchedule(parsed);
  };

  return (
    <div style={{ backgroundColor: '#F8FAFC', border: '1px solid #E2E8F0', borderRadius: '12px', padding: '16px' }}>
      {/* Header with Title and Mode Switcher */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '12px', flexWrap: 'wrap', gap: '8px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
          <Clock size={16} color="#E9610B" />
          <span style={{ fontWeight: '700', fontSize: '13px', color: '#1E293B' }}>Opening Hours (Weekly Schedule)</span>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
          <button
            type="button"
            onClick={applyCustomPreset}
            style={{
              padding: '4px 8px',
              fontSize: '11px',
              fontWeight: '600',
              borderRadius: '6px',
              border: '1px solid #CBD5E1',
              backgroundColor: 'white',
              color: '#334155',
              cursor: 'pointer'
            }}
          >
            Custom Template
          </button>
          <button
            type="button"
            onClick={applyStandardAll}
            style={{
              padding: '4px 8px',
              fontSize: '11px',
              fontWeight: '600',
              borderRadius: '6px',
              border: '1px solid #CBD5E1',
              backgroundColor: 'white',
              color: '#334155',
              cursor: 'pointer'
            }}
          >
            All 10AM - 11PM
          </button>
          <button
            type="button"
            onClick={() => setIsTextMode(!isTextMode)}
            style={{
              padding: '4px 8px',
              fontSize: '11px',
              fontWeight: '600',
              borderRadius: '6px',
              border: '1px solid #E9610B',
              backgroundColor: isTextMode ? '#E9610B' : '#FFF7ED',
              color: isTextMode ? 'white' : '#E9610B',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '4px'
            }}
          >
            {isTextMode ? <List size={12} /> : <Edit3 size={12} />}
            {isTextMode ? 'Table Mode' : 'Quick Paste Text'}
          </button>
        </div>
      </div>

      {isTextMode ? (
        <div>
          <textarea
            value={rawText}
            onChange={handleRawTextChange}
            rows={7}
            placeholder={`Monday: 10:00 AM – 12:00 AM\nTuesday: 11:00 AM – 9:00 PM\nWednesday: 10:00 AM – 10:00 PM\nThursday: 10:00 AM – 10:00 PM\nFriday: 10:00 AM – 11:00 PM\nSaturday: 9:00 AM – 11:00 PM\nSunday: Closed`}
            style={{
              width: '100%',
              padding: '10px 12px',
              borderRadius: '8px',
              border: '1px solid #CBD5E1',
              fontSize: '13px',
              lineHeight: '1.5',
              fontFamily: 'monospace',
              outline: 'none',
              boxSizing: 'border-box',
              backgroundColor: 'white'
            }}
          />
          <div style={{ fontSize: '11px', color: '#64748B', marginTop: '4px' }}>
            Tip: You can paste daily hours directly (e.g. <code>Monday: 10:00 AM - 12:00 AM</code>).
          </div>
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: '6px' }}>
          {schedule.map((item, idx) => (
            <div
              key={item.day}
              style={{
                display: 'flex',
                alignItems: 'center',
                backgroundColor: 'white',
                border: '1px solid #E2E8F0',
                borderRadius: '8px',
                padding: '7px 10px',
                gap: '8px',
                fontSize: '13px'
              }}
            >
              {/* Day Label */}
              <div style={{ width: '92px', fontWeight: '700', color: '#1E293B', flexShrink: 0 }}>
                {item.day}
              </div>

              {/* Status Toggle Button */}
              <button
                type="button"
                onClick={() => handleToggleDay(idx)}
                style={{
                  padding: '4px 9px',
                  borderRadius: '6px',
                  fontSize: '11px',
                  fontWeight: '700',
                  border: 'none',
                  cursor: 'pointer',
                  backgroundColor: item.isOpen ? '#DCFCE7' : '#FEE2E2',
                  color: item.isOpen ? '#15803D' : '#B91C1C',
                  width: '64px',
                  textAlign: 'center',
                  flexShrink: 0
                }}
              >
                {item.isOpen ? '● Open' : '✕ Closed'}
              </button>

              {/* Time Inputs */}
              {item.isOpen ? (
                <div style={{ display: 'flex', alignItems: 'center', gap: '6px', flex: 1, minWidth: 0 }}>
                  <input
                    type="text"
                    value={item.openTime}
                    onChange={(e) => handleTimeChange(idx, 'openTime', e.target.value)}
                    placeholder="10:00 AM"
                    style={{
                      width: '90px',
                      padding: '4px 8px',
                      borderRadius: '6px',
                      border: '1px solid #CBD5E1',
                      fontSize: '12px',
                      textAlign: 'center',
                      outline: 'none'
                    }}
                  />
                  <span style={{ color: '#64748B', fontSize: '12px' }}>to</span>
                  <input
                    type="text"
                    value={item.closeTime}
                    onChange={(e) => handleTimeChange(idx, 'closeTime', e.target.value)}
                    placeholder="11:00 PM"
                    style={{
                      width: '90px',
                      padding: '4px 8px',
                      borderRadius: '6px',
                      border: '1px solid #CBD5E1',
                      fontSize: '12px',
                      textAlign: 'center',
                      outline: 'none'
                    }}
                  />

                  {/* Copy to other days button */}
                  <button
                    type="button"
                    title={`Copy ${item.day}'s hours to all other days`}
                    onClick={() => handleCopyDayToRest(idx)}
                    style={{
                      marginLeft: 'auto',
                      padding: '4px 8px',
                      borderRadius: '6px',
                      border: '1px solid #E2E8F0',
                      backgroundColor: '#F8FAFC',
                      color: '#475569',
                      fontSize: '11px',
                      cursor: 'pointer',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '3px',
                      flexShrink: 0
                    }}
                  >
                    {copiedDay === item.day ? <Check size={11} color="#15803D" /> : <Copy size={11} />}
                    {copiedDay === item.day ? 'Copied!' : 'Copy to all'}
                  </button>
                </div>
              ) : (
                <div style={{ flex: 1, color: '#94A3B8', fontSize: '12px', fontStyle: 'italic', paddingLeft: '4px' }}>
                  Closed all day
                </div>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
