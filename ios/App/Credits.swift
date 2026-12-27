import Foundation

/// Whom the player writes to, and where the privacy policy lies on the web.
enum Support {
    static let mail = "contato@wellproapp.com"
    /// The page that Alex put on the air on 27/12/2026. The settings show the link as long as there is an address here.
    static let privacyPolicy = URL(string: "https://wellproapp.com/privacidade/jogo")
}

/// The credits of what this app really contains, from src/credits.ts. The notices of the Bible and of Jolt are read from their own files.
enum Credits {
    struct Section: Identifiable {
        let id: String
        let text: [String]
    }

    static let sections = [
        Section(id: "Texto bíblico", text: [
            "As legendas identificadas como Bíblia Livre são trechos literais dos versículos citados. Os colchetes da BLIVRE, que marcam palavras acrescentadas pelos tradutores, não aparecem nas falas usadas aqui.",
            "A ordem das passagens é o roteiro editorial de leitura do Bíblia Conectada: uma ordem ampla, não uma cronologia histórica harmonizada.",
        ]),
        Section(id: "Narrativa do jogo", text: [
            "Os textos com a etiqueta Narrativa do jogo são autorais, inspirados nas passagens dos Evangelhos que cada missão indica. Não são citações bíblicas nem transcrições históricas.",
        ]),
        Section(id: "Lugares e relevo", text: [
            "Geocodificação: OpenBible.info Bible Geocoding Data, CC BY 4.0.",
            "Relevo: AWS Terrain Tiles (Mapzen), com SRTM e GMTED2010 (USGS) e ETOPO1 (NOAA). O fundo do lago é criação do jogo.",
        ]),
        Section(id: "Moradores e vegetação", text: [
            "Os moradores são personagens adultos com esqueleto, criados para o jogo a partir de estudos de figura e rosto gerados com IA. Têm condições de uso separadas da licença MIT do código.",
            "Os pescadores, os animais e parte dos objetos também foram gerados com IA, na Tripo. O corpo de Jesus e o de parte dos moradores, no Rodin 2.5. Esqueletos, roupas em movimento e acabamento são trabalho do projeto.",
            "O ícone do aplicativo foi gerado com IA, no Higgsfield.",
            "As cenas do clipe de abertura foram geradas com IA, no Muse Video 2.0, pelo Higgsfield. A música do clipe foi sintetizada por um programa nosso.",
            "Cascas das árvores: Bark Willow 02, de Charlotte Baglioni, e Palm Tree Bark, de Dimitrios Savva e Rico Cilliers. Poly Haven, CC0.",
        ]),
        Section(id: "Movimento", text: [
            "O modo de andar e de esperar das pessoas parte de gravações de uma pessoa real: The 100STYLE Dataset, de Ian Mason, Sebastian Starke e Taku Komura, CC BY 4.0, zenodo.org/records/8127870. As gravações foram cortadas, resumidas e adaptadas aos corpos do jogo.",
            "O andar e o correr usam também gravações de várias pessoas da Carnegie Mellon University, na conversão de Bruce Hahne. The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.",
        ]),
        Section(id: "Materiais e céus", text: [
            "Chão, pedra, madeira e palha: materiais do Poly Haven, CC0, usados como referência de superfície. Não são escaneamentos de Cafarnaum.",
            "Céu da manhã: Kloofendal 48d Partly Cloudy, de Greg Zaal e Jarod Guest. Entardecer: Evening Road 01, de Jarod Guest e Sergej Majboroda. Noite: Qwantani Moonrise, de Greg Zaal e Jarod Guest. Poly Haven, CC0.",
        ]),
        Section(id: "Sons", text: [
            "Passos, objetos e água usam trechos de PotatokingXII, Nox_Sound, HenKonen, Fantozzi, Kenney Vleugels e laughatlantic, sob CC0. As gravações de natureza vêm do Freesound, também sob CC0. São registros modernos.",
        ]),
        Section(id: "O que é recriação", text: [
            "Este jogo é uma recriação, não uma reconstituição histórica. O traçado das casas e dos caminhos é uma composição sobre o relevo medido em época moderna.",
            "A quantidade de moradores, as rotinas, os ofícios, as bancas e o porto são escolhas de cenário e jogabilidade.",
            "Nas missões, o que dizem as pessoas sem nome no texto, as tarefas e a hora do dia são criação do jogo. As vidas dos doentes que ele encontra nas ruas também são.",
            "Onde ficam Simão e André na praia e a distância de “um pouco mais adiante” (Marcos 1:19) são escolhas do jogo.",
        ]),
    ]
}
