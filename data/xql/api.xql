xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : Entry point of the Edirom DTS (Distributed Text Services) API.
 : Routes incoming requests with roaster according to the OpenAPI definition in data/api/api.json
 : and dispatches them to the handler functions declared here (entry point, collection,
 : navigation and document endpoints). Errors are returned as API error responses.
 :)

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace api="http://www.edirom.de/api";
declare namespace json="http://www.json.org";
declare namespace output="http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace svg="http://www.w3.org/2000/svg";
declare namespace exist="http://exist.sourceforge.net/NS/exist";

(: IMPORTS ================================================================= :)

import module namespace request="http://exist-db.org/xquery/request";
import module namespace roaster="http://e-editiones.org/roaster";

import module namespace errors="http://www.edirom.de/xquery/errors" at "../xqm/errors.xqm";
import module namespace dts-util="http://www.edirom.de/api/dts-util" at "../xqm/dts-util.xqm";
import module namespace dts-document="http://www.edirom.de/api/dts-document" at "../xqm/dts-document.xqm";
import module namespace dts-navigation="http://www.edirom.de/api/dts-navigation" at "../xqm/dts-navigation.xqm";

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : list of definition files to use
 : These are the OpenAPI definition files, relative to the application root, that roaster
 : uses to map requests to handler functions.
 :)
declare variable $api:definitions := ("data/api/api.json");


(:~
 : DTS-oriented route handlers
 :
 : Handler for the API entry point. Returns the DTS EntryPoint document with the URIs of the
 : collection, navigation and document endpoints, derived from the current request URL.
 :
 : @param $request the roaster request map
 : @return a json:value element describing the DTS EntryPoint
 :)
declare function api:entryPoint ($request as map(*)) {
    let $base-url := substring-before(request:get-url(), "/api")
    return
        <json:value>
            <context json:name="@context">https://dtsapi.org/context/v1.0.json</context>
            <dtsVersion>1.0</dtsVersion>
            <id json:name="@id">{concat($base-url, "/api/")}</id>
            <type json:name="@type">EntryPoint</type>
            <collection>{dts-util:buildCollectionURI($base-url, (), (), ())}</collection>
            <navigation>{dts-util:buildNavigationURI($base-url, (), (), (), (), (), (), ())}</navigation>
            <document>{dts-util:buildDocumentURI($base-url, (), (), (), (), (), (), (), (), (), ())}</document>
        </json:value>
};

(:~
 : Handler for the collection endpoint. Currently a placeholder that only returns a message.
 :
 : @param $request the roaster request map
 : @return a map with a placeholder message
 :)
declare function api:collection ($request as map(*)) {
    map {
        "message": "This is a collection endpoint."
     }
};

(:~
 : Handler for the DTS navigation endpoint.
 : Reads the parameters "resource" (required) and "ref", "start", "end", "down", "tree" and
 : "lang" (optional) from the request and delegates to dts-navigation:navigation.
 :
 : @param $request the roaster request map; parameters are read from $request?parameters
 : @return a 200 response of media type application/ld+json containing the navigation, or an
 :         error response if the navigation cannot be built
 :)
declare function api:navigation ($request as map(*)) {
    let $resource := xs:string($request?parameters?resource)
    let $mediaType := "application/ld+json"
    return
        try {
            let $navigation := dts-navigation:navigation(
                $resource,
                if (exists($request?parameters?ref)) then xs:string($request?parameters?ref) else "",
                if (exists($request?parameters?start)) then xs:string($request?parameters?start) else "",
                if (exists($request?parameters?end)) then xs:string($request?parameters?end) else "",
                if (exists($request?parameters?down)) then xs:integer($request?parameters?down) else (),
                if (exists($request?parameters?tree)) then xs:string($request?parameters?tree) else "",
                if (exists($request?parameters?lang)) then xs:string($request?parameters?lang) else ""
            )
            return
                roaster:response(200, $mediaType, $navigation)
        } catch * {
            errors:sendResponse($err:code, $err:description)
        }
};

(:~
 : Handler for the DTS document endpoint.
 : Reads "resource", "tree" and "mediaType" from the request, plus the optional "ref", "start",
 : "end", "lang", "idPrefix", "htmlProfile" and "unwrap" parameters, and delegates to
 : dts-document:document. The response carries a Link header pointing to the collection
 : endpoint of the resource.
 :
 : @param $request the roaster request map; parameters are read from $request?parameters
 : @return a 200 response with the document in the requested media type, or an error response
 :         if the document cannot be built
 :)
declare function api:document ($request as map(*)) {
    let $base-url := substring-before(request:get-url(), "/api")
    let $resource := xs:string($request?parameters?resource)
    let $mediaType := xs:string($request?parameters?mediaType)
    let $headers := map {
        "Link": concat($base-url, '/api/collection/?resource=', $resource, '; rel="collection"')
    }
    let $htmlParameters := map {
        "lang": if (exists($request?parameters?lang)) then xs:string($request?parameters?lang) else "",
        "idPrefix": if (exists($request?parameters?idPrefix)) then xs:string($request?parameters?idPrefix) else "",
        "htmlProfile": if (exists($request?parameters?htmlProfile)) then xs:string($request?parameters?htmlProfile) else $dts-document:defaultHTMLProfile
    }
    let $xmlParameters := map {
        "unwrap": if (exists($request?parameters?unwrap)) then xs:boolean($request?parameters?unwrap) else false()
    }
    return
        try {
            let $document := dts-document:document(
                $resource,
                if (exists($request?parameters?ref)) then xs:string($request?parameters?ref) else "",
                if (exists($request?parameters?start)) then xs:string($request?parameters?start) else "",
                if (exists($request?parameters?end)) then xs:string($request?parameters?end) else "",
                xs:string($request?parameters?tree),
                $mediaType,
                $htmlParameters,
                $xmlParameters
            )
            return
                roaster:response(200, $mediaType, $document, $headers)
        } catch * {
            errors:sendResponse($err:code, $err:description)
        }
    

    
};
(: end of route handlers :)

(:~
 : This function "knows" all modules and their functions
 : that are imported here 
 : You can leave it as it is, but it has to be here
 :
 : @param $name the QName of the handler function as given in the API definition
 : @return the function item with arity 1 for that name; used by roaster to resolve handlers
 :)
declare function api:lookup ($name as xs:string) {
    function-lookup(xs:QName($name), 1)
};

(: util:declare-option("output:indent", "no"), :)
roaster:route($api:definitions, api:lookup#1)