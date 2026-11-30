// Reference places around Hyderabad used by the donor and request forms.

class Place {
  final String name;
  final double lat;
  final double lng;
  const Place({required this.name, required this.lat, required this.lng});
}

const List<Place> kAreas = [
  Place(name: 'Ameerpet', lat: 17.4375, lng: 78.4483),
  Place(name: 'Punjagutta', lat: 17.4279, lng: 78.4510),
  Place(name: 'Banjara Hills', lat: 17.4156, lng: 78.4347),
  Place(name: 'Jubilee Hills', lat: 17.4325, lng: 78.4070),
  Place(name: 'Madhapur', lat: 17.4483, lng: 78.3915),
  Place(name: 'Gachibowli', lat: 17.4401, lng: 78.3489),
  Place(name: 'Kondapur', lat: 17.4622, lng: 78.3568),
  Place(name: 'Kukatpally', lat: 17.4948, lng: 78.3996),
  Place(name: 'Miyapur', lat: 17.4969, lng: 78.3548),
  Place(name: 'Begumpet', lat: 17.4447, lng: 78.4664),
  Place(name: 'Secunderabad', lat: 17.4399, lng: 78.4983),
  Place(name: 'Tarnaka', lat: 17.4284, lng: 78.5386),
  Place(name: 'Uppal', lat: 17.4058, lng: 78.5591),
  Place(name: 'Himayatnagar', lat: 17.4020, lng: 78.4850),
  Place(name: 'Abids', lat: 17.3930, lng: 78.4730),
  Place(name: 'Nampally', lat: 17.3920, lng: 78.4680),
  Place(name: 'Khairatabad', lat: 17.4118, lng: 78.4610),
  Place(name: 'Masab Tank', lat: 17.4010, lng: 78.4530),
  Place(name: 'Mehdipatnam', lat: 17.3959, lng: 78.4331),
  Place(name: 'Tolichowki', lat: 17.3984, lng: 78.4127),
  Place(name: 'Charminar', lat: 17.3616, lng: 78.4747),
  Place(name: 'Malakpet', lat: 17.3730, lng: 78.5010),
  Place(name: 'Dilsukhnagar', lat: 17.3688, lng: 78.5247),
  Place(name: 'LB Nagar', lat: 17.3457, lng: 78.5522),
];

const List<Place> kHospitals = [
  Place(name: 'NIMS, Punjagutta', lat: 17.4216, lng: 78.4521),
  Place(name: 'Gandhi Hospital, Musheerabad', lat: 17.4243, lng: 78.5035),
  Place(name: 'Osmania General Hospital, Afzalgunj', lat: 17.3717, lng: 78.4741),
  Place(name: 'Apollo Hospitals, Jubilee Hills', lat: 17.4155, lng: 78.4122),
  Place(name: 'Yashoda Hospitals, Somajiguda', lat: 17.4253, lng: 78.4583),
  Place(name: 'CARE Hospitals, Banjara Hills', lat: 17.4127, lng: 78.4484),
  Place(name: 'KIMS Hospitals, Secunderabad', lat: 17.4350, lng: 78.4869),
  Place(name: 'Niloufer Hospital, Red Hills', lat: 17.3990, lng: 78.4657),
  Place(name: 'Continental Hospitals, Gachibowli', lat: 17.4177, lng: 78.3398),
  Place(name: 'Owaisi Hospital, Santoshnagar', lat: 17.3420, lng: 78.5080),
];

const Place kCity = Place(name: 'Hyderabad', lat: 17.4065, lng: 78.4772);
