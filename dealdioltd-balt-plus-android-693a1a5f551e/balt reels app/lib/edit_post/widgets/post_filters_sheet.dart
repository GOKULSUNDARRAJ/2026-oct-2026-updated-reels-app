import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';

class PostFilterItem {
  final String name;
  final ColorFilter? filter;

  const PostFilterItem({required this.name, this.filter});
}

class PostFiltersData {
  static const List<PostFilterItem> allFilters = [
    PostFilterItem(name: 'Normal', filter: null),
    PostFilterItem(name: 'Clarendon', filter: ColorFilter.mode(Color(0x33007AFF), BlendMode.colorBurn)),
    PostFilterItem(name: 'Gingham', filter: ColorFilter.mode(Color(0x22E6E6FA), BlendMode.softLight)),
    PostFilterItem(name: 'Moon', filter: ColorFilter.mode(Color(0xFF808080), BlendMode.saturation)),
    PostFilterItem(name: 'Lark', filter: ColorFilter.mode(Color(0x22FFD700), BlendMode.colorDodge)),
    PostFilterItem(name: 'Reyes', filter: ColorFilter.mode(Color(0x33FFDAB9), BlendMode.softLight)),
    PostFilterItem(name: 'Juno', filter: ColorFilter.mode(Color(0x33FF4500), BlendMode.overlay)),
    PostFilterItem(name: 'Slumber', filter: ColorFilter.mode(Color(0x448B4513), BlendMode.softLight)),
    PostFilterItem(name: 'Crema', filter: ColorFilter.mode(Color(0x22FFF8DC), BlendMode.multiply)),
    PostFilterItem(name: 'Ludwig', filter: ColorFilter.mode(Color(0x22FF8C00), BlendMode.overlay)),
    PostFilterItem(name: 'Aden', filter: ColorFilter.mode(Color(0x33D8BFD8), BlendMode.color)),
    PostFilterItem(name: 'Perpetua', filter: ColorFilter.mode(Color(0x3300FA9A), BlendMode.softLight)),
    PostFilterItem(name: 'Sepia', filter: ColorFilter.mode(Color(0xAA704214), BlendMode.color)),
    PostFilterItem(name: 'B&W', filter: ColorFilter.mode(Color(0xFF000000), BlendMode.saturation)),
  ];
}

class PostFiltersSheet extends StatelessWidget {
  final String? selectedFilterName;
  final String? mediaPath;
  final String? mockUrl;
  final Uint8List? thumbnailBytes;
  final ValueChanged<PostFilterItem> onSelectFilter;

  const PostFiltersSheet({
    super.key,
    required this.selectedFilterName,
    required this.mediaPath,
    required this.mockUrl,
    required this.thumbnailBytes,
    required this.onSelectFilter,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Photo Filters',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: PostFiltersData.allFilters.length,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemBuilder: (context, index) {
                final item = PostFiltersData.allFilters[index];
                final isSelected = selectedFilterName == item.name ||
                    (selectedFilterName == null && item.name == 'Normal');
                return GestureDetector(
                  onTap: () {
                    onSelectFilter(item);
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ColorFiltered(
                              colorFilter: item.filter ?? const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                              child: mediaPath != null && File(mediaPath!).existsSync()
                                  ? Image.file(File(mediaPath!), fit: BoxFit.cover)
                                  : (thumbnailBytes != null
                                      ? Image.memory(thumbnailBytes!, fit: BoxFit.cover)
                                      : Image.network(
                                          mockUrl ?? 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=200',
                                          fit: BoxFit.cover,
                                        )),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.name,
                          style: TextStyle(
                            color: isSelected ? const Color(0xFF007AFF) : Colors.white70,
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
