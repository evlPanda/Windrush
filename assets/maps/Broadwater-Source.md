# Gold Coast Broadwater terrain

Source: City of Gold Coast, Gold Coast DTM (2024), licensed CC BY 2.5 Australia.
- Dataset: https://researchdata.edu.au/gold-coast-dtm/3801538
- Licence: https://creativecommons.org/licenses/by/2.5/au/
- Image service: https://maps1.goldcoast.qld.gov.au/arcgis/rest/services/Image_Service/CoGC_DTM_1m_WGS84/ImageServer
- Exported 21 December 2026: bounds WGS84 153.385,-27.995,153.475,-27.91, EPSG:32756, 1770 × 1886 Float32 TIFF, 5.02043380957 m per pixel. Actual exported extent (metres) 537856.079076,6903249.916470 to 546742.246919,6912718.454634.
- Game adaptation: downsampled to 885 × 943, spacing 10.04086761914 m; terrain elevations quantized to centimetres. The source's uniform -2.165 m water fill and missing offshore data are replaced with modeled lagoon depths and an offshore shelf. The variable surveyed elevations and landforms are retained. Buildings and vegetation are stylized.
- Reproduction: `python3 tools/import_broadwater.py <exported.tif>` (NumPy required).

The terrain is adapted for arcade simulation and recreational gameplay.

## Shearwater

A separate north Broadwater map uses the same licensed City of Gold Coast service. Exported 21 December 2026, EPSG:32756, 1770 × 2686 Float32 TIFF, 5.02043380957 m per pixel. Extent (metres) 537856.079076,6903249.916470 to 546742.246919,6916734.801682. The northern 1000 rows of the downsampled 885 × 1343 grid form the separate 885 × 1000 Shearwater map (approximately 8.9 × 10.0 km), with the same modeled water-depth method. Shearwater Park launch is just offshore of the council's published park location at -27.910793,153.407814 (https://www.goldcoast.qld.gov.au/Things-to-do/Parks-gardens-reserves/Park-Finder/Shearwater-Park). Reproduce with `python3 tools/import_broadwater.py <northern-export.tif> --shearwater`.

Shearwater street polygons: City of Gold Coast Road Segments, CC BY 3.0 Australia (https://researchdata.edu.au/road-segments/3802453). Retrieved 21 December 2026 from https://services.arcgis.com/3vStCH7NDoBOZ5zn/ArcGIS/rest/services/Road_Segment/FeatureServer/0/query with envelope 538300,6911200,540400,6914100 in EPSG:32756; output EPSG:32756. Geometry adapted into road surfaces and street-aligned stylized houses. The information is provided to assist in field investigations. All locations, dimensions and depths shown are to be confirmed on site. Reproduce with `python3 tools/import_shearwater_streets.py <road-export.json> <northern-export.tif>`.

Crab Island and Shearwater Park use the surveyed shore contours with stylized mangrove and park trees. Bayview Harbour's four towers are stylized landmarks using published approximate locations and floor counts, referenced from https://bayview-harbour.com.au/ and https://mapcarta.com/W519174690.
