import Testing
@testable import RumboKit

struct PlaceWordsTests {
    @Test func eachDrawingSaysWhatItIs() {
        let words = ["fuel": "Gasolina", "food": "Comida", "workshop": "Taller", "bank": "Banco", "shop": "Tienda",
                     "health": "Salud", "gym": "Deporte", "hotel": "Hotel", "clothes": "Ropa", "photo": "Para ver", "bus": "Bus",
                     "home": "Casa", "work": "Trabajo", "mark": "Marcador", "destination": "Destino", "place": "Lugar"]
        for (picture, word) in words { #expect(PlaceWords.kind(picture: picture) == word) }
        #expect(PlaceWords.kind(picture: "dot") == nil)
    }

    @Test func theDotsSayTheirClass() {
        #expect(PlaceWords.kind(tileClass: "pharmacy") == "Farmacia")
        #expect(PlaceWords.kind(tileClass: "school") == "Colegio")
        #expect(PlaceWords.kind(tileClass: "place_of_worship") == "Iglesia")
        #expect(PlaceWords.kind(tileClass: "park") == "Parque")
        #expect(PlaceWords.kind(tileClass: "bar") == "Bar")
        #expect(PlaceWords.kind(tileClass: "something_new") == nil)
    }

    @Test func theLabelSaysOnlyWhatIsKnown() {
        #expect(PlaceWords.label(name: "Convento de la Popa", kind: "Marcador") == PlaceLabel(title: "Convento de la Popa", detail: "Marcador"))
        #expect(PlaceWords.label(name: "", kind: "Gasolina") == PlaceLabel(title: "Gasolina", detail: ""))
        #expect(PlaceWords.label(name: "Torre del Reloj", kind: nil) == PlaceLabel(title: "Torre del Reloj", detail: ""))
        #expect(PlaceWords.label(name: "Casa", kind: "casa") == PlaceLabel(title: "Casa", detail: ""))
        #expect(PlaceWords.label(name: "  ", kind: nil) == nil)
    }
}
